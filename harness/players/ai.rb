require 'json'
require 'net/http'

class AiPlayer
    class Error < StandardError
    end

    URL = 'https://openrouter.ai/api/v1/chat/completions'

    # Where each provider's OpenAI-compatible endpoint is, and which settings (environment or .env) override it.
    PROVIDERS = {
        'openrouter' => {'url' => URL, 'url_setting' => 'AI_API_URL', 'key_setting' => 'AI_API_KEY'},
        'lmstudio' => {'url' => 'http://localhost:1234/v1/chat/completions', 'url_setting' => 'LMSTUDIO_URL', 'model_setting' => 'LMSTUDIO_MODEL'}
    }

    LANGUAGES = {'it' => 'Italian', 'en' => 'English'}

    GUIDES = {'it' => 'README.adoc', 'en' => 'README.en.adoc'}

    STOP = /^== (Espansioni per adulti|Adult expansions)$/

    ENV_FILE = File.join(__dir__, '..', '..', '.env')

    attr_reader :exchange

    def initialize(model)
        @model = model
    end

    def decide(game, request)
        name = @model['provider'] || 'openrouter'

        provider = PROVIDERS[name] || raise(Error, "unknown provider #{name}")

        key = setting(provider['key_setting']) if provider['key_setting']

        raise Error, "#{provider['key_setting']} is not set" if provider['key_setting'] && (key.nil? || key.empty?)

        model = (setting(provider['model_setting']) if provider['model_setting']) || @model['model']

        messages = messages(game, request)

        body = {
            'model' => model,
            'messages' => messages,
            'max_tokens' => 4000,
            'response_format' => {
                'type' => 'json_schema',
                'json_schema' => {'name' => request['kind'], 'strict' => true, 'schema' => schema(request)}
            }
        }

        body['usage'] = {'include' => true} if name == 'openrouter'

        started = Time.now

        response = post(setting(provider['url_setting']) || provider['url'], key, body)

        content = response.dig('choices', 0, 'message', 'content')

        @exchange = {
            'model' => model,
            'kind' => request['kind'],
            'player' => request['player'],
            'messages' => messages,
            'response' => content,
            'usage' => usage(response),
            'seconds' => (Time.now - started).round(1)
        }

        raise Error, 'empty response' if content.nil? || content.strip.empty?

        action(request, parse(content))
    end

    def messages(game, request)
        [
            {'role' => 'system', 'content' => system_prompt(game, request['player'])},
            {'role' => 'user', 'content' => user_prompt(game, request)}
        ]
    end

    def setting(name)
        return ENV[name] if ENV[name] && !ENV[name].empty?

        return nil unless File.exist?(ENV_FILE)

        File.readlines(ENV_FILE, encoding: 'UTF-8').each do |line|
            key, value = line.strip.split('=', 2)

            value = value.to_s.strip.delete_prefix('"').delete_suffix('"')

            return value if key == name && !value.empty?
        end

        nil
    end

    def post(url, key, body)
        url = URI(url)

        http = Net::HTTP.new(url.host, url.port)

        http.use_ssl = url.scheme == 'https'
        http.open_timeout = 15
        http.read_timeout = 120

        post = Net::HTTP::Post.new(url)

        post['Authorization'] = "Bearer #{key}" if key
        post['Content-Type'] = 'application/json'
        post['X-Title'] = 'Oneshot'

        post.body = JSON.generate(body)

        response = http.request(post)

        data = JSON.parse(response.body) rescue {}

        raise Error, "HTTP #{response.code}: #{data.dig('error', 'message') || response.body.to_s[0, 200]}" unless response.is_a?(Net::HTTPSuccess)

        raise Error, data.dig('error', 'message') if data['error']

        data
    rescue SocketError, SystemCallError, Net::OpenTimeout, Net::ReadTimeout, OpenSSL::SSL::SSLError => error
        raise Error, "#{error.class}: #{error.message}"
    end

    def usage(response)
        usage = response['usage'] || {}

        {'prompt' => usage['prompt_tokens'].to_i, 'completion' => usage['completion_tokens'].to_i, 'cost' => usage['cost']&.to_f}
    end

    def parse(content)
        json = content[/\{.*\}/m]

        raise Error, 'response is not JSON' unless json

        JSON.parse(json)
    rescue JSON::ParserError => error
        raise Error, "invalid JSON: #{error.message[0, 100]}"
    end

    def action(request, data)
        return data unless request['kind'] == 'turn'

        case data['action']
        when 'play_editor' then {'action' => 'play', 'card' => 'editor', 'text' => data['text']}
        when 'close' then {'action' => 'close', 'title' => data['title'], 'text' => data['text']}
        else data.slice('action', 'card', 'text')
        end
    end

    def actions(options)
        {
            'play' => !options['play'].empty?,
            'play_editor' => options['editor'],
            'discard' => options['discard'],
            'draw' => options['draw'],
            'close' => options['close']
        }.select { |_, allowed| allowed }.keys
    end

    def schema(request)
        properties = case request['kind']
        when 'cover'
            {'text' => string, 'inspiration' => {'type' => 'array', 'items' => {'type' => 'integer'}}}
        when 'ending'
            {'text' => string}
        when 'turn'
            {
                'action' => {'type' => 'string', 'enum' => actions(request['options'])},
                'card' => {'type' => 'integer'},
                'title' => string,
                'text' => string
            }
        when 'vote'
            {'vote' => {'type' => 'boolean'}, 'reason' => string}
        when 'milestone'
            {'choice' => {'type' => 'integer'}, 'text' => string}
        when 'season'
            {'renew' => {'type' => 'boolean'}, 'reason' => string}
        end

        {'type' => 'object', 'properties' => properties, 'required' => properties.keys, 'additionalProperties' => false}
    end

    def string()
        {'type' => 'string'}
    end

    def system_prompt(game, player)
        "#{intro(game, player)}\nThese are the rules of the game:\n\n#{guide(game)}\n"
    end

    def guide(game)
        File.read(File.join(__dir__, '..', '..', GUIDES[game.state['language']]), encoding: 'UTF-8').split(STOP).first
    end

    def intro(game, player)
        state = game.state

        others = game.players.each_with_index.reject { |_, index| index == player }.map { |other, _| other['name'] }

        table = game.solo? ? 'You are playing alone (solo mode, the editor rules apply).' : "The other players at the table are: #{others.join(', ')}."

        <<~PROMPT
            You are #{game.players[player]['name']}, a player of Oneshot, a cooperative storytelling card game in manga style. #{table}

            Play well: tell a coherent, surprising and moving story together, follow the current Goal, use the Element cards in a way that fits, and reach the Epilogue before the Element deck runs out.

            Write all story text in #{LANGUAGES[state['language']]}. Keep each contribution short: one to three sentences that continue the story from where it is. Titles are short.

            Answer only with the JSON object that is asked for.
        PROMPT
    end

    def user_prompt(game, request)
        state = game.state

        locale = Decks.locale(state['language'])

        player = game.players[request['player']]

        lines = []

        lines << "Base set: #{state['base']}. Expansions: #{state['expansions'].empty? ? 'none' : state['expansions'].join(', ')}. Difficulty: #{state['difficulty']}."
        lines << "Season #{state['season']}, chapter #{state['chapter']}, stage: #{locale['stages'][Game::STAGES[state['stage']]]}. Seasons completed: #{state['seasons_completed']}."
        lines << "Cards left in the Element deck: #{state['deck'].size}."
        lines << "Current Goal: #{state['milestone']['text']}" if state['milestone']
        lines << "Editor's request for this chapter: #{card(state['editor'], locale)}" if state['editor']
        lines << ''
        lines << 'The story so far:'
        lines << ''
        lines.concat(story(game, locale))
        lines << ''
        lines << 'Your hand:'
        lines.concat(player['hand'].each_with_index.map { |hand, index| "#{index}: #{card(hand, locale)}" })
        lines << '(empty)' if player['hand'].empty?
        lines << ''
        lines << task(game, request, locale)

        if request['names']
            names = request['names'].map { |name| "#{name['text']} (#{name['gender']}#{', born in the other world' if name['table'] == 'fantasy'})" }

            lines << ''
            lines << "Name reserve: #{names.join(', ')}. Use it only when the story truly needs a new character with a name. Prefer the characters already in the story, and never introduce a character just to use one of these names."
        end

        lines.join("\n")
    end

    def story(game, locale)
        names = game.players.map { |player| player['name'] }

        lines = game.state['log'].filter_map do |entry|
            name = names[entry['player']] if entry['player']

            case entry['kind']
            when 'cover' then "[Cover] #{name}: #{entry['text']}"
            when 'chapter' then "\n## Season #{entry['season']}, chapter #{entry['chapter']} (#{locale['stages'][entry['stage']]}). Goal: #{entry['card']['text']}"
            when 'play' then "#{name} plays #{card(entry['card'], locale)}#{' (editor request)' if entry['editor']}: #{entry['text']}"
            when 'discard' then "#{name} discards a card and draws."
            when 'draw' then "#{name} draws a card."
            when 'proposal' then "#{name} proposes to close the chapter as \"#{entry['title']}\": #{entry['text']}"
            when 'vote' then "#{name} votes #{entry['vote'] ? 'yes' : 'no'}#{": #{entry['text']}" if entry['text']}"
            when 'rejected' then 'The proposal is rejected; play goes on.'
            when 'closed' then "Chapter closed: \"#{entry['title']}\"."
            when 'season_completed' then "Season #{entry['season']} completed."
            when 'milestone' then "#{name} chooses the next Goal: #{entry['card']['text']}#{" — #{entry['text']}" if entry['text']}"
            when 'renew' then "#{name} votes #{entry['renew'] ? 'to renew' : 'to stop'}#{": #{entry['text']}" if entry['text']}"
            when 'cancelled' then 'The Element deck is empty: the editor cancels the series.'
            end
        end

        lines.empty? ? ['(nothing yet)'] : lines
    end

    def card(card, locale)
        "[#{locale['types'][card['group']] || card['group']}] #{card['text']}"
    end

    def task(game, request, locale)
        case request['kind']
        when 'cover'
            if game.solo?
                text = "Write the cover: who the protagonist is and where the story takes place, in two or three sentences. Include the protagonist's name and what they want, and do not give away the current Goal."

                cards = request['inspiration'].each_with_index.map { |card, index| "#{index}: #{card(card, locale)}" }

                text += " Take inspiration from these cards: #{cards.join('; ')}. In \"inspiration\" list the indexes of the cards you used."

                text += " Call the protagonist #{request['name']['text']} (#{request['name']['gender'] == 'male' ? 'a boy or a man' : 'a girl or a woman'})." if request['name']
            else
                text = 'Write your part of the cover: add one new detail about the protagonist or the world, in a single sentence. Do not contradict the details already given and do not give away the current Goal. If you need an idea, take inspiration from a card in your hand, without playing it, and put its index in "inspiration"; otherwise leave "inspiration" empty.'

                text += " If the protagonist's name has not been said yet and you give it, use #{request['name']['text']} (#{request['name']['gender'] == 'male' ? 'a boy or a man' : 'a girl or a woman'})." if request['name']

                text += " The cover ends with you: if the protagonist's name or what they want more than anything has not been said yet, your detail must give it." if game.state['pending']['queue'].size == 1
            end

            "#{text} Answer with {\"text\": ..., \"inspiration\": [...]}."
        when 'turn'
            options = request['options']

            allowed = []

            allowed << '"play": play the card with index "card" from your hand and narrate it in "text"' unless options['play'].empty?
            allowed << '"play_editor": play the editor\'s request and narrate it in "text"' if options['editor']
            allowed << '"discard": discard the card with index "card" and draw (no story)' if options['discard']
            allowed << '"draw": your hand is empty, draw a card' if options['draw']
            allowed << '"close": propose to close the chapter, with a short "title" for the chapter (without the word chapter or its number) and the closing scene in "text"' if options['close']

            "It is your turn. Choose an action:\n- #{allowed.join("\n- ")}\nAnswer with {\"action\", \"card\", \"title\", \"text\"}; use 0 and \"\" for the fields you do not need."
        when 'vote'
            proposal = request['proposal']

            "#{game.players[proposal['player']]['name']} proposes to close the chapter as \"#{proposal['title']}\": #{proposal['text']}\nDo you accept? Answer with {\"vote\": true or false, \"reason\": a short sentence}."
        when 'milestone'
            choices = request['choices'].each_with_index.map { |choice, index| "#{index}: #{choice['text']}" }

            text = "Choose the next Goal:\n#{choices.join("\n")}\nAnswer with {\"choice\": the index, \"text\": ...}"

            request['new_season'] ? "#{text}; \"text\" opens the new season in one sentence." : "#{text}; leave \"text\" empty."
        when 'season'
            'The season is over. Do you want to renew the series for another season? Answer with {"renew": true or false, "reason": a short sentence}.'
        when 'ending'
            'The series has been cancelled. Write a short final scene that wraps up the story. Answer with {"text": ...}.'
        end
    end
end
