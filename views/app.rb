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

    draw do
        HTML.div 'app-view' do
            ToolbarView(self) { |view| @toolbar_view = view }

            CardsView(self) { |view| @cards_view = view }
        end
    end

    def initialize()
        @decks = []
        @locale = {}

        language = Document.getElementById('lang').value

        HTTP.get("/cards.json?lang=#{language}") do |data|
            @locale = data['locale']
            @decks = data['decks']

            refresh
        end
    end

    def refresh()
        return if !@element

        @toolbar_view.draw
        @cards_view.draw
    end

    def select_deck(deck_id)
        @deck_id = deck_id

        refresh
    end

    def cards()
        decks = @deck_id ? @decks.select { |deck| deck['id'] == @deck_id } : @decks

        decks.flat_map do |deck|
            milestones = deck['milestones'].keys.flat_map do |stage|
                step = @locale['stages'].keys.index(stage) + 1

                deck['milestones'][stage].map do |text|
                    card(deck, 'milestone', stage, @locale['stages'][stage], text, step)
                end
            end

            elements = deck['elements'].keys.flat_map do |type|
                deck['elements'][type].map do |text|
                    card(deck, 'element', type, @locale['types'][type], text)
                end
            end

            milestones + elements
        end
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
