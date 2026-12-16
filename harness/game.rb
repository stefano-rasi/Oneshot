require 'json'
require 'time'

require_relative '../decks'

class Game
    class Invalid < StandardError
    end

    STAGES = ['beginning', 'incident', 'turning_point', 'climax', 'epilogue']

    DIFFICULTIES = ['easy', 'normal', 'hard']

    HAND = 5

    BASE_ELEMENTS = 50

    EXPANSION_ELEMENTS = 16

    MILESTONES = 6

    INSPIRATION = 3

    SOLO_CLOSE = 3

    REMOVED = {
        'easy' => [0, 0],
        'normal' => [10, 5],
        'hard' => [20, 10]
    }

    SOLO_REMOVED = {
        'easy' => 10,
        'normal' => 20,
        'hard' => 30
    }

    FOLDER = File.join(__dir__, 'games')

    attr_reader :state

    def self.create(language:, base:, expansions:, difficulty:, players:)
        decks = Decks.all(language).to_h { |deck| [deck['id'], deck] }

        elements = elements(decks[base]).shuffle.first(BASE_ELEMENTS)

        expansions.each do |id|
            elements += elements(decks[id]).shuffle.first(EXPANSION_ELEMENTS)
        end

        milestones = STAGES.to_h do |stage|
            texts = decks[base]['milestones'][stage].shuffle.first(MILESTONES)

            [stage, texts.map { |text| card(base, 'milestone', stage, text) }]
        end

        game = new(
            'id' => new_id(),
            'language' => language,
            'base' => base,
            'expansions' => expansions,
            'difficulty' => difficulty,
            'players' => players.map { |player| player.merge('hand' => []) },
            'deck' => elements.shuffle,
            'milestones' => milestones,
            'stage' => 0,
            'milestone' => nil,
            'season' => 1,
            'chapter' => 1,
            'seasons_completed' => 0,
            'editor' => nil,
            'editor_played' => false,
            'chapter_plays' => 0,
            'chapter_players' => [],
            'turn' => 0,
            'phase' => nil,
            'pending' => {},
            'result' => nil,
            'log' => []
        )

        game.setup()

        game
    end

    def self.new_id()
        base = Time.now.strftime('%Y-%m%d-%H%M')

        id = base

        number = 1

        while File.exist?(File.join(FOLDER, "#{id}.json"))
            number += 1

            id = "#{base}-#{number}"
        end

        id
    end

    def self.elements(deck)
        deck['elements'].flat_map do |type, texts|
            texts.map { |text| card(deck['id'], 'element', type, text) }
        end
    end

    def self.card(deck, kind, group, text)
        {'deck' => deck, 'kind' => kind, 'group' => group, 'text' => text}
    end

    def self.load(id)
        raise Invalid, id unless id.match?(/\A[\w-]+\z/)

        path = File.join(FOLDER, "#{id}.json")

        File.exist?(path) ? new(JSON.parse(read(path))) : nil
    end

    def self.all()
        Dir.glob(File.join(FOLDER, '*.json')).sort_by { |path| File.mtime(path) }.reverse.map do |path|
            new(JSON.parse(read(path)))
        end
    end

    def self.read(path)
        attempts = 0

        begin
            File.read(path, encoding: 'UTF-8')
        rescue Errno::EACCES
            attempts += 1

            raise if attempts > 20

            sleep 0.05

            retry
        end
    end

    def initialize(state)
        @state = state
    end

    def save()
        Dir.mkdir(FOLDER) unless Dir.exist?(FOLDER)

        path = File.join(FOLDER, "#{id}.json")

        File.write("#{path}.tmp", JSON.pretty_generate(@state), encoding: 'UTF-8')

        attempts = 0

        begin
            File.rename("#{path}.tmp", path)
        rescue Errno::EACCES
            attempts += 1

            raise if attempts > 20

            sleep 0.05

            retry
        end
    end

    def append(exchange)
        Dir.mkdir(FOLDER) unless Dir.exist?(FOLDER)

        File.write(calls_path(), JSON.generate(exchange.merge('time' => Time.now.iso8601)) + "\n", mode: 'a', encoding: 'UTF-8')
    end

    def calls_path()
        File.join(FOLDER, "#{id}.calls.jsonl")
    end

    def delete()
        [File.join(FOLDER, "#{id}.json"), calls_path()].each do |path|
            File.delete(path) if File.exist?(path)
        end
    end

    def id()
        @state['id']
    end

    def players()
        @state['players']
    end

    def solo?()
        players.size == 1
    end

    def over?()
        @state['phase'] == 'over'
    end

    def setup()
        players.each { |player| refill(player) }

        removed = solo? ? SOLO_REMOVED[difficulty] : REMOVED[difficulty][0] + REMOVED[difficulty][1] * @state['expansions'].size

        @state['deck'].shift(removed)

        @state['milestone'] = @state['milestones']['beginning'].shift

        @state['name'] = suggested_name()

        log('setup', 'removed' => removed, 'deck' => @state['deck'].size, 'name' => @state['name'])

        if solo?
            inspiration = @state['deck'].shift(INSPIRATION)

            @state['deck'].concat(inspiration)

            phase('cover', 'queue' => [0], 'inspiration' => inspiration)
        else
            phase('cover', 'queue' => players.each_index.to_a)
        end
    end

    def suggested_name()
        pick_name('japanese', ['male', 'female'].sample)
    end

    def pick_name(table, gender, used = [])
        names = Decks.names[table]

        first = (names[gender] - used).sample

        surname = (names['surname'] - used).sample

        {'gender' => gender, 'table' => table, 'text' => "#{first} #{surname}"}
    end

    def used_words()
        @state['log'].flat_map { |entry| [entry['text'], entry['title']] }.compact.join(' ').scan(/[[:alpha:]]+/)
    end

    def name_reserve()
        used = used_words() + @state['name']['text'].split

        reserve = [pick_name('japanese', 'female', used), pick_name('japanese', 'male', used)]

        reserve << pick_name('fantasy', ['male', 'female'].sample, used) if @state['expansions'].include?('isekai')

        reserve
    end

    def named(texts)
        offered = @state.delete('reserve') || []

        words = texts.compact.join(' ').scan(/[[:alpha:]]+/)

        offered.select { |name| words.include?(name['text'].split.first) }
    end

    def difficulty()
        @state['difficulty']
    end

    def request()
        pending = @state['pending']

        case @state['phase']
        when 'cover'
            {'kind' => 'cover', 'player' => pending['queue'].first, 'inspiration' => pending['inspiration'], 'name' => @state['name']}
        when 'turn'
            {'kind' => 'turn', 'player' => @state['turn'], 'options' => options(), 'names' => (@state['reserve'] ||= name_reserve())}
        when 'vote'
            {'kind' => 'vote', 'player' => pending['queue'].first, 'proposal' => pending['proposal']}
        when 'milestone'
            {'kind' => 'milestone', 'player' => pending['player'], 'choices' => pending['choices'], 'new_season' => pending['new_season']}
        when 'season'
            {'kind' => 'season', 'player' => pending['queue'].first}
        when 'ending'
            {'kind' => 'ending', 'player' => @state['turn']}
        end
    end

    def options()
        hand = players[@state['turn']]['hand']

        {
            'play' => hand.each_index.to_a,
            'editor' => !@state['editor'].nil?,
            'discard' => !hand.empty?,
            'draw' => hand.empty?,
            'close' => can_close?()
        }
    end

    def can_close?()
        if solo?
            @state['chapter_plays'] >= SOLO_CLOSE && @state['editor_played']
        else
            @state['chapter_players'].size == players.size
        end
    end

    def apply(action)
        raise Invalid, 'game over' if over?

        raise Invalid, 'action is not an object' unless action.is_a?(Hash)

        case @state['phase']
        when 'cover' then cover(action)
        when 'turn' then turn(action)
        when 'vote' then vote(action)
        when 'milestone' then milestone(action)
        when 'season' then season(action)
        when 'ending' then ending(action)
        end
    end

    def cover(action)
        pending = @state['pending']

        story = text(action)

        player = pending['queue'].first

        cards = solo? ? pending['inspiration'] : players[player]['hand']

        indexes = Array(action['inspiration']).select { |index| index.is_a?(Integer) && index >= 0 && index < cards.size }.uniq

        pending['queue'].shift

        entry = {'player' => player, 'text' => story}

        entry['inspiration'] = indexes.map { |index| cards[index] } unless indexes.empty?

        log('cover', entry)

        start_chapter() if pending['queue'].empty?
    end

    def turn(action)
        player = @state['turn']

        hand = players[player]['hand']

        case action['action']
        when 'play'
            story = text(action)

            if action['card'] == 'editor'
                raise Invalid, 'no editor request' unless @state['editor']

                card = @state['editor']

                @state['editor'] = nil
                @state['editor_played'] = true
            else
                card = hand.delete_at(index(action['card'], hand.size))
            end

            @state['chapter_plays'] += 1
            @state['chapter_players'] |= [player]

            entry = {'player' => player, 'card' => card, 'text' => story, 'editor' => action['card'] == 'editor'}

            names = named([story])

            entry['names'] = names unless names.empty?

            log('play', entry)

            next_turn()
        when 'discard'
            card = hand.delete_at(index(action['card'], hand.size))

            @state.delete('reserve')

            log('discard', 'player' => player, 'card' => card)

            draw(player) && next_turn()
        when 'draw'
            raise Invalid, 'hand is not empty' unless hand.empty?

            @state.delete('reserve')

            log('draw', 'player' => player)

            draw(player) && next_turn()
        when 'close'
            raise Invalid, 'chapter cannot be closed yet' unless can_close?()

            proposal = {'player' => player, 'title' => text(action, 'title'), 'text' => text(action)}

            names = named([proposal['title'], proposal['text']])

            log('proposal', names.empty? ? proposal : proposal.merge('names' => names))

            if solo?
                close(player, proposal)
            else
                queue = (1...players.size).map { |offset| (player + offset) % players.size }

                phase('vote', 'queue' => queue, 'proposal' => proposal, 'votes' => [])
            end
        else
            raise Invalid, "unknown action #{action['action'].inspect}"
        end
    end

    def vote(action)
        pending = @state['pending']

        raise Invalid, 'vote must be true or false' unless [true, false].include?(action['vote'])

        player = pending['queue'].shift

        pending['votes'] << action['vote']

        log('vote', 'player' => player, 'vote' => action['vote'], 'text' => text(action, 'reason', required: false))

        return unless pending['queue'].empty?

        yes = pending['votes'].count(true)

        proposal = pending['proposal']

        if yes >= pending['votes'].size - yes
            close(proposal['player'], proposal)
        else
            log('rejected', 'player' => proposal['player'])

            phase('turn')

            next_turn()
        end
    end

    def close(player, proposal)
        log('closed', 'player' => player, 'title' => proposal['title'], 'chapter' => @state['chapter'])

        @state['turn'] = player

        if @state['stage'] == STAGES.size - 1
            @state['seasons_completed'] += 1

            log('season_completed', 'season' => @state['season'])

            if @state['milestones']['beginning'].empty?
                finish('closed')
            else
                phase('season', 'player' => player, 'queue' => players.each_index.map { |offset| (player + offset) % players.size }, 'votes' => [])
            end
        else
            offer(player, @state['stage'] + 1, false)
        end
    end

    def offer(player, stage, new_season)
        choices = @state['milestones'][STAGES[stage]].shift(2)

        phase('milestone', 'player' => player, 'stage' => stage, 'choices' => choices, 'new_season' => new_season)
    end

    def milestone(action)
        pending = @state['pending']

        choices = pending['choices']

        chosen = choices.delete_at(index(action['choice'], choices.size))

        @state['milestones'][STAGES[pending['stage']]].concat(choices)

        @state['milestone'] = chosen
        @state['stage'] = pending['stage']

        if pending['new_season']
            @state['season'] += 1
            @state['chapter'] = 1
        else
            @state['chapter'] += 1
        end

        log('milestone', 'player' => pending['player'], 'card' => chosen, 'text' => pending['new_season'] ? text(action, 'text', required: false) : nil)

        @state['turn'] = (pending['player'] + 1) % players.size

        return unless players.all? { |player| refill(player) }

        start_chapter()
    end

    def season(action)
        pending = @state['pending']

        raise Invalid, 'renew must be true or false' unless [true, false].include?(action['renew'])

        player = pending['queue'].shift

        pending['votes'] << action['renew']

        log('renew', 'player' => player, 'renew' => action['renew'], 'text' => text(action, 'reason', required: false))

        return unless pending['queue'].empty?

        yes = pending['votes'].count(true)
        no = pending['votes'].size - yes

        if yes > no || (yes == no && pending['votes'].first)
            offer(pending['player'], 0, true)
        else
            finish('closed')
        end
    end

    def ending(action)
        log('ending', 'player' => @state['turn'], 'text' => text(action))

        finish('cancelled')
    end

    def start_chapter()
        @state['chapter_plays'] = 0
        @state['chapter_players'] = []
        @state['editor'] = nil
        @state['editor_played'] = false

        if solo?
            @state['editor'] = @state['deck'].shift

            return cancel() unless @state['editor']
        end

        log('chapter', 'season' => @state['season'], 'chapter' => @state['chapter'], 'stage' => STAGES[@state['stage']], 'card' => @state['milestone'], 'editor' => @state['editor'])

        phase('turn')
    end

    def refill(player)
        while player['hand'].size < HAND
            card = @state['deck'].shift

            return cancel() unless card

            player['hand'] << card
        end

        true
    end

    def draw(player)
        card = @state['deck'].shift

        return cancel() unless card

        players[player]['hand'] << card

        true
    end

    def cancel()
        log('cancelled', 'player' => @state['turn'])

        phase('ending')

        false
    end

    def finish(result)
        @state['result'] = result

        log('over', 'result' => result, 'seasons' => @state['seasons_completed'])

        phase('over')
    end

    def next_turn()
        @state['turn'] = (@state['turn'] + 1) % players.size
    end

    def phase(name, pending = {})
        @state['phase'] = name
        @state['pending'] = pending
    end

    def log(kind, entry = {})
        @state['log'] << {'kind' => kind}.merge(entry)
    end

    def index(value, size)
        raise Invalid, "card #{value.inspect} is not between 0 and #{size - 1}" unless value.is_a?(Integer) && value >= 0 && value < size

        value
    end

    def text(action, key = 'text', required: true)
        value = action[key]

        if value.is_a?(String) && !value.strip.empty?
            value.strip
        elsif required
            raise Invalid, "missing #{key}"
        end
    end
end
