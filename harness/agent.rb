# Command line for outside agents (GitHub Copilot agent mode, Cline, ...) that play the simulator's agent seats.
#
#   ruby harness/agent.rb next [--seat ID] [--wait SECONDS]   wait for the next decision and print it
#   ruby harness/agent.rb list                                 list the decisions waiting for an answer
#
# See harness/agent.md for the whole loop.

require 'json'

FOLDER = File.expand_path(File.join(__dir__, 'games', 'agent'))

$stdout.sync = true

def pending(seat)
    Dir.glob(File.join(FOLDER, '*.request.json')).sort_by { |path| File.mtime(path) }.filter_map do |path|
        request = JSON.parse(File.read(path, encoding: 'UTF-8')) rescue next

        request['file'] = path.delete_prefix("#{File.expand_path(File.join(__dir__, '..'))}/")

        request if seat.nil? || request['model'] == seat
    end
end

def fields(schema)
    schema['properties'].map do |name, property|
        type = property['enum'] ? "one of #{property['enum'].map(&:inspect).join(', ')}" : property['type']

        type = 'array of integers' if property['type'] == 'array'

        "#{name} (#{type})"
    end.join(', ')
end

def show(request)
    puts "Request #{request['id']} · game #{request['game']} · seat #{request['player']} · #{request['kind']}"
    puts "Rules: #{request['guide']} (read it once, up to the adult expansions). Full request: #{request['file']}"
    puts
    puts request['intro']
    puts request['prompt']
    puts
    puts "Answer with one JSON object with exactly these fields: #{fields(request['schema'])}."
    puts "Write it, and nothing else, to: #{request['answer']}"
end

command = ARGV.shift

options = ARGV.each_slice(2).to_h

seat = options['--seat']

case command
when 'next'
    deadline = Time.now + (options['--wait'] || 600).to_i

    loop do
        request = pending(seat).first

        if request
            show(request)

            exit 0
        end

        if Time.now > deadline
            puts 'No decision is waiting. Start a game with an agent seat in the Simulator, or press Chapter / Game on its page.'

            exit 2
        end

        sleep 1
    end
when 'list'
    requests = pending(seat)

    puts 'No decision is waiting.' if requests.empty?

    requests.each { |request| puts "#{request['id']} · #{request['player']} · #{request['kind']} → #{request['answer']}" }
else
    puts File.read(__FILE__).lines.drop(1).take_while { |line| line.start_with?('#') }.map { |line| line.sub(/^# ?/, '') }.join

    exit 1
end
