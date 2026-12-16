require 'json'
require 'base64'

require 'opal'
require 'sinatra'
require 'asciidoctor'

require_relative 'lib/decks'

JAVASCRIPT = {}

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

    def link(path, language = self.language)
        language == Decks::LANGUAGES.first ? path : "#{path}?lang=#{language}"
    end
end

get '/' do
    redirect link('/cards')
end

get '/cards' do
    @page = 'cards'

    slim :cards
end

get '/cards.json' do
    content_type 'application/json'

    {locale: locale, decks: Decks.all(language)}.to_json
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

get '/app.js' do
    content_type 'application/javascript'

    files = Dir[File.join(__dir__, '{views,lib/view}', '**', '*.rb')]

    version = files.map { |file| [file, File.mtime(file)] }

    if JAVASCRIPT[:version] != version
        builder = Opal::Builder.new

        builder.append_paths(__dir__)

        builder.build('opal')
        builder.build('views/app.rb')

        source_map = Base64.strict_encode64(JSON.dump(builder.source_map.as_json))

        JAVASCRIPT[:code] = "#{builder}\n//# sourceMappingURL=data:application/json;base64,#{source_map}"
        JAVASCRIPT[:version] = version
    end

    JAVASCRIPT[:code]
end
