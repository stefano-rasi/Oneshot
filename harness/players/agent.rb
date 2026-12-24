require 'json'
require 'time'
require 'fileutils'
require 'securerandom'

require_relative 'ai'

# A seat played by an outside agent (GitHub Copilot agent mode, Cline, ...): each decision is written to
# harness/games/agent/<id>.request.json and the agent answers in <id>.answer.json. See harness/agent.md.
class AgentPlayer < AiPlayer
    class Stopped < StandardError
    end

    FOLDER = File.expand_path(File.join(__dir__, '..', 'games', 'agent'))

    ROOT = File.expand_path(File.join(__dir__, '..', '..'))

    TIMEOUT = 900

    def self.relative(path)
        path.delete_prefix("#{ROOT}/")
    end

    def decide(game, request)
        FileUtils.mkdir_p(FOLDER)

        id = "#{game.id}-#{Time.now.strftime('%Y%m%d%H%M%S')}-#{SecureRandom.hex(3)}"

        request_path = File.join(FOLDER, "#{id}.request.json")
        answer_path = File.join(FOLDER, "#{id}.answer.json")

        messages = messages(game, request)

        pending = {
            'id' => id,
            'game' => game.id,
            'model' => @model['id'],
            'player' => game.players[request['player']]['name'],
            'kind' => request['kind'],
            'created' => Time.now.iso8601,
            'guide' => GUIDES[game.state['language']],
            'intro' => intro(game, request['player']),
            'prompt' => messages.last['content'],
            'schema' => schema(request),
            'answer' => self.class.relative(answer_path)
        }

        File.write("#{request_path}.tmp", JSON.pretty_generate(pending), encoding: 'UTF-8')
        File.rename("#{request_path}.tmp", request_path)

        started = Time.now

        content = wait(game, answer_path)

        @exchange = {
            'model' => @model['id'],
            'kind' => request['kind'],
            'player' => request['player'],
            'messages' => messages,
            'response' => content,
            'usage' => {'prompt' => 0, 'completion' => 0, 'cost' => nil},
            'seconds' => (Time.now - started).round(1)
        }

        raise Error, 'empty response' if content.strip.empty?

        action(request, parse(content))
    ensure
        [request_path, answer_path].compact.each { |path| File.delete(path) if File.exist?(path) }
    end

    def wait(game, path)
        timeout = (setting('AGENT_TIMEOUT') || TIMEOUT).to_i

        deadline = Time.now + timeout

        loop do
            if File.exist?(path)
                sleep 0.5

                return File.read(path, encoding: 'UTF-8')
            end

            raise Stopped, 'stopped while waiting for the agent' if Harness.stopping?(game.id)

            raise Error, "no answer from the agent within #{timeout} seconds" if Time.now > deadline

            sleep 1
        end
    end
end
