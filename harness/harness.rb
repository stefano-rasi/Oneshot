require 'yaml'

require_relative 'game'
require_relative 'players/random'
require_relative 'players/ai'
require_relative 'players/agent'

module Harness
    extend self

    SEATS = 6

    ADULT = ['ecchi', 'hentai']

    LIMIT = 1000

    RUNNING = {}

    LOCK = Mutex.new

    def models()
        YAML.safe_load(File.read(File.join(__dir__, 'models.yml'), encoding: 'UTF-8'))
    end

    def model(id)
        models.find { |model| model['id'] == id }
    end

    def player(model)
        case model['type']
        when 'random' then RandomPlayer.new
        when 'ai' then AiPlayer.new(model)
        when 'agent' then AgentPlayer.new(model)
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
        usage = game.players[exchange['player']]['usage'] ||= {'calls' => 0, 'prompt' => 0, 'completion' => 0, 'cost' => nil}

        usage['calls'] += 1
        usage['prompt'] += exchange['usage']['prompt']
        usage['completion'] += exchange['usage']['completion']
        usage['cost'] = usage['cost'].to_f + exchange['usage']['cost'] if exchange['usage']['cost']

        game.append(exchange)
    end

    def cost(game)
        costs = game.players.filter_map { |player| player.dig('usage', 'cost') }

        costs.empty? ? nil : costs.sum
    end

    def running?(id)
        LOCK.synchronize { RUNNING.key?(id) }
    end

    def start(id, target)
        LOCK.synchronize do
            return if RUNNING.key?(id)

            RUNNING[id] = false
        end

        Thread.new do
            game = Game.load(id)

            run(game, target) do
                flag = LOCK.synchronize { RUNNING[id] }

                flag == :delete ? game.delete : game.save

                flag
            end
        rescue AgentPlayer::Stopped
        rescue StandardError => error
            warn "#{id}: #{error.class}: #{error.message}"
        ensure
            LOCK.synchronize { RUNNING.delete(id) }
        end
    end

    def stopping?(id)
        LOCK.synchronize { RUNNING[id] }
    end

    def stop(id, flag = true)
        LOCK.synchronize { RUNNING[id] = flag if RUNNING.key?(id) }
    end

    def run(game, target)
        chapter = [game.state['season'], game.state['chapter']]

        cover = game.state['phase'] == 'cover'

        LIMIT.times do
            break unless step(game)

            break if block_given? && yield

            break if target == 'step'

            break if game.over?

            break if target == 'chapter' && cover && game.state['phase'] != 'cover'

            break if target == 'chapter' && game.state['phase'] == 'turn' && [game.state['season'], game.state['chapter']] != chapter
        end
    end
end
