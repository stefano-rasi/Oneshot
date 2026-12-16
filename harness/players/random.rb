class RandomPlayer
    def decide(game, request)
        case request['kind']
        when 'cover'
            {'text' => '…', 'inspiration' => inspiration(game, request)}
        when 'turn'
            turn(game, request)
        when 'vote'
            {'vote' => rand < 0.75}
        when 'milestone'
            {'choice' => rand(request['choices'].size), 'text' => '…'}
        when 'season'
            {'renew' => rand < 0.5}
        when 'ending'
            {'text' => '…'}
        end
    end

    def inspiration(game, request)
        cards = request['inspiration'] || game.players[request['player']]['hand']

        cards.each_index.to_a.sample(rand(0..2))
    end

    def turn(game, request)
        options = request['options']

        if options['close'] && rand < 0.5
            {'action' => 'close', 'title' => '…', 'text' => '…'}
        elsif options['editor'] && (options['play'].empty? || rand < 0.4)
            {'action' => 'play', 'card' => 'editor', 'text' => '…'}
        elsif options['draw']
            {'action' => 'draw'}
        elsif rand < 0.1
            {'action' => 'discard', 'card' => options['play'].sample}
        else
            name = request['names'].sample['text'] if request['names'] && rand < 0.2

            {'action' => 'play', 'card' => options['play'].sample, 'text' => ['…', name].compact.join(' ')}
        end
    end
end
