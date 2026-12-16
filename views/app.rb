require 'json'

require 'lib/view/html'
require 'lib/view/http'
require 'lib/view/view'
require 'lib/view/window'
require 'lib/view/document'

require_relative 'toolbar'
require_relative 'cards'

class AppView
    include View

    attr_reader :decks
    attr_reader :locale
    attr_reader :deck_id
    attr_reader :compact

    draw do
        HTML.div 'app-view' do
            ToolbarView(self) { |view| @toolbar_view = view }

            CardsView(self) { |view| @cards_view = view }
        end
    end

    def initialize()
        @decks = []
        @locale = {}

        @compact = Window.localStorage.getItem('compact') == 'true'

        language = Document.getElementById('lang').value

        HTTP.get("/cards.json?lang=#{language}") do |data|
            @locale = data['locale']
            @decks = data['decks']

            refresh
        end

        Window.addEventListener('keydown') { |event| on_keydown(Native(event)) }
    end

    def refresh()
        return if !@element

        @toolbar_view.draw
        @cards_view.draw
    end

    def toggle_compact()
        @compact = !@compact

        Window.localStorage.setItem('compact', @compact.to_s)

        @toolbar_view.draw
        @cards_view.layout
    end

    def on_keydown(event)
        return if event.ctrlKey || event.shiftKey || event.altKey || event.metaKey

        toggle_compact if event.key == 'v'
    end

    def select_deck(deck_id)
        @deck_id = deck_id

        refresh
    end

    # Cards grouped by deck and by stage or type, in deck order.
    def groups()
        decks = @deck_id ? @decks.select { |deck| deck['id'] == @deck_id } : @decks

        decks.flat_map do |deck|
            milestones = deck['milestones'].keys.map do |stage|
                step = @locale['stages'].keys.index(stage) + 1
                label = @locale['stages'][stage]

                cards = deck['milestones'][stage].map do |text|
                    card(deck, 'milestone', stage, label, text, step)
                end

                group(deck, 'milestone', stage, label, cards)
            end

            elements = deck['elements'].keys.map do |type|
                label = @locale['types'][type]

                cards = deck['elements'][type].map do |text|
                    card(deck, 'element', type, label, text)
                end

                group(deck, 'element', type, label, cards)
            end

            milestones + elements
        end
    end

    def cards()
        groups.flat_map { |group| group['cards'] }
    end

    def group(deck, kind, group, label, cards)
        {
            'deck' => deck,
            'kind' => kind,
            'group' => group,
            'label' => label,
            'cards' => cards
        }
    end

    def card(deck, kind, group, label, text, step = nil)
        {
            'deck' => deck,
            'kind' => kind,
            'group' => group,
            'label' => label,
            'text' => text,
            'step' => step,
            'steps' => @locale['stages'].size
        }
    end
end

Window.addEventListener('load') do
    app = AppView.new()

    Document.getElementById('app').appendChild(app.element)
end
