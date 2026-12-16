require 'uri'

require 'sinatra'
require 'asciidoctor'

require_relative 'decks'
require_relative 'harness/harness'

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

    def game()
        @game ||= (Game.load(params[:id]) rescue nil) || halt(404)
    end

    def harness_card(card)
        @harness_decks ||= Decks.all(game.state['language']).to_h { |deck| [deck['id'], deck] }

        milestone = card['kind'] == 'milestone'

        card.merge(
            'deck' => @harness_decks[card['deck']],
            'label' => milestone ? locale['stages'][card['group']] : locale['types'][card['group']],
            'step' => milestone ? Game::STAGES.index(card['group']) + 1 : nil,
            'steps' => Game::STAGES.size
        )
    end

    def models_summary(game)
        game.players.map { |player| Harness.model(player['model'])&.fetch('name') || player['model'] }.tally.map do |name, count|
            count > 1 ? "#{name} ×#{count}" : name
        end.join(', ')
    end

    def harness_path(game)
        game.state['log'].each_with_object([]) do |entry, path|
            case entry['kind']
            when 'chapter'
                path << {'season' => entry['season'], 'chapter' => entry['chapter'], 'stage' => entry['stage'], 'text' => entry['card']['text'], 'title' => nil}
            when 'closed'
                path.last['title'] = entry['title'] if path.last
            end
        end
    end

    def player_name(index)
        game.players[index]['name']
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
    document('guide', Decks.guide(language), 'names' => link('/names'))
end

get '/harness' do
    @page = 'harness'

    @decks = Decks.all(language).reject { |deck| Harness::ADULT.include?(deck['id']) }

    @models = Harness.models

    @games = Game.all

    @deck_names = Decks.all(language).to_h { |deck| [deck['id'], [deck['icon'], deck['name']].compact.join(' ')] }

    slim :'harness/index'
end

post '/harness' do
    decks = Decks.all(language).reject { |deck| Harness::ADULT.include?(deck['id']) }

    bases = decks.select { |deck| deck['kind'] == 'base' }.map { |deck| deck['id'] }

    expansions = decks.select { |deck| deck['kind'] == 'expansion' }.map { |deck| deck['id'] }

    count = params[:count].to_i.clamp(1, Harness::SEATS)

    seats = Array(params[:seats]).first(count)

    redirect link('/harness') unless seats.size == count && seats.all? { |seat| Harness.model(seat) }

    game = Harness.create(
        language: language,
        base: bases.include?(params[:base]) ? params[:base] : bases.first,
        expansions: Array(params[:expansions]) & expansions,
        difficulty: Game::DIFFICULTIES.include?(params[:difficulty]) ? params[:difficulty] : 'normal',
        seats: seats
    )

    game.save

    redirect link("/harness/#{game.id}")
end

get '/harness/:id' do
    @page = 'harness'

    @path = "/harness/#{game.id}"

    slim :'harness/game'
end

post '/harness/:id/delete' do
    Harness.stop(game.id, :delete)

    game.delete

    redirect link('/harness')
end

post '/harness/:id/step' do
    unless Harness.running?(game.id)
        if params[:target] == 'step'
            Harness.run(game, 'step')

            game.save
        else
            Harness.start(game.id, params[:target])
        end
    end

    redirect link("/harness/#{game.id}")
end

post '/harness/:id/stop' do
    Harness.stop(game.id)

    redirect link("/harness/#{game.id}")
end
