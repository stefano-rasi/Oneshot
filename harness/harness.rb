require 'yaml'

require_relative 'game'
require_relative 'players/random'
require_relative 'players/ai'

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
        when 'openrouter' then AiPlayer.new(model)
        end
    end

    def create(language:, base:, expansions:, difficulty:, seats:)
        players = seats.map.with_index do |id, seat|
            model = model(id)

            {'model' => model['id'], 'name' => "#{model['name']} #{seat + 1}"}
        end

        Game.create(language: language, base: base, expansions: expansions, difficulty: difficulty, players: players)
    end

    def step(game)
        request = game.request

        return false unless request

        player = player(model(game.players[request['player']]['model']))

        begin
            action = player.decide(game, request)

            game.apply(action)
        rescue Game::Invalid, AiPlayer::Error => error
            game.log('invalid', 'player' => request['player'], 'error' => error.message, 'action' => action)

            game.apply(RandomPlayer.new.decide(game, request))
        ensure
            record(game, player.exchange) if player.respond_to?(:exchange) && player.exchange
        end

        true
    end

    def record(game, exchange)
        usage = game.players[exchange['player']]['usage'] ||= {'calls' => 0, 'prompt' => 0, 'completion' => 0, 'cost' => 0.0}

        usage['calls'] += 1
        usage['prompt'] += exchange['usage']['prompt']
        usage['completion'] += exchange['usage']['completion']
        usage['cost'] += exchange['usage']['cost']

        game.append(exchange)
    end

    def cost(game)
        game.players.sum { |player| player.dig('usage', 'cost') || 0 }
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
