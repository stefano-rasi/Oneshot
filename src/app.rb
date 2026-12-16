require 'uri'

require 'sinatra'
require 'asciidoctor'

require_relative 'lib/decks'

set :root, File.expand_path('..', __dir__)
set :views, File.join(__dir__, 'templates')

helpers do
    def language
        @language ||= Decks.language(params[:lang])
    end

    def locale
        @locale ||= Decks.locale(language)
    end

    def document(name)
        @page = name

        @guide = Asciidoctor.convert(Decks.document(name, language), safe: :safe, attributes: {'showtitle' => true})

        slim :guide
    end

    # Italian is the default language, so it needs no parameter.
    def link(path, language = self.language, deck: nil)
        query = {}

        query['deck'] = deck if deck
        query['lang'] = language if language != Decks::LANGUAGES.first

        query.empty? ? path : "#{path}?#{URI.encode_www_form(query)}"
    end
end

get '/' do
    redirect link('/cards')
end

get '/cards' do
    @page = 'cards'

    @decks = Decks.all(language)

    @deck_id = params[:deck] if @decks.any? { |deck| deck['id'] == params[:deck] }

    @groups = Decks.groups(@decks.select { |deck| @deck_id.nil? || deck['id'] == @deck_id }, locale)

    slim :cards
end

get '/cards.js' do
    content_type 'application/javascript'

    send_file File.join(__dir__, 'scripts', 'cards.js')
end

get '/list' do
    @page = 'list'

    @decks = Decks.all(language)

    slim :list
end

get '/guide' do
    document('guide')
end

get '/diary' do
    document('diary')
end
