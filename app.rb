require 'uri'

require 'sinatra'
require 'asciidoctor'

require_relative 'decks'

helpers do
    def language
        @language ||= Decks.language(params[:lang])
    end

    def locale
        @locale ||= Decks.locale(language)
    end

    def document(page, text, attributes = {})
        @page = page

        @guide = Asciidoctor.convert(text, safe: :safe, attributes: {'showtitle' => true}.merge(attributes))

        slim :guide
    end

    def link(path, language = self.language, deck: nil, set: nil, compact: false)
        query = {}

        query['deck'] = deck if deck
        query['set'] = set if set
        query['compact'] = '1' if compact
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

    @compact = params[:compact] == '1'

    @groups = Decks.groups(@decks.select { |deck| @deck_id.nil? || deck['id'] == @deck_id }, locale)

    slim :cards
end

get '/names' do
    @page = 'names'

    @names = Decks.names

    @set_id = params[:set] if @names.key?(params[:set])

    @set = @names[@set_id || @names.keys.first]

    slim :names
end

get '/guide' do
    document('guide', Decks.guide(language), 'diary' => link('/diary'), 'names' => link('/names'))
end

get '/diary' do
    document('diary', Decks.diary(language))
end
