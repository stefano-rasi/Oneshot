require 'yaml'

require_relative 'game'
require_relative 'random_player'

module Harness
    extend self

    SEATS = 6

    ADULT = ['ecchi', 'hentai']

    LIMIT = 1000

    def models()
        YAML.safe_load(File.read(File.join(__dir__, 'models.yml'), encoding: 'UTF-8'))
    end

    def model(id)
        models.find { |model| model['id'] == id }
    end

    def player(model)
        case model['type']
        when 'random' then RandomPlayer.new
        end
    end

    def create(language:, base:, expansions:, difficulty:, seats:)
        players = seats.filter_map.with_index do |id, seat|
            model = model(id)

            {'model' => model['id'], 'name' => "#{model['name']} #{seat + 1}"} if model
        end

        Game.create(language: language, base: base, expansions: expansions, difficulty: difficulty, players: players)
    end

    def step(game)
        request = game.request

        return false unless request

        player = player(model(game.players[request['player']]['model']))

        action = player.decide(game, request)

        begin
            game.apply(action)
        rescue Game::Invalid => error
            game.log('invalid', 'player' => request['player'], 'error' => error.message, 'action' => action)

            game.apply(RandomPlayer.new.decide(game, request))
        end

        true
    end

    def run(game, target)
        chapter = [game.state['season'], game.state['chapter']]

        LIMIT.times do
            break unless step(game)

            break if target == 'step'

            break if game.over?

            break if target == 'chapter' && game.state['phase'] == 'turn' && [game.state['season'], game.state['chapter']] != chapter
        end
    end
end
