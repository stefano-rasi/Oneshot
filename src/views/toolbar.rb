require 'lib/view/html'
require 'lib/view/view'
require 'lib/view/window'

class ToolbarView
    include View

    draw do
        HTML.div 'toolbar-view' do
            HTML.div 'deck-buttons' do
                button(@app.locale['all'], @app.deck_id.nil?) { @app.select_deck(nil) }

                @app.decks.each do |deck|
                    name = [deck['icon'], deck['name']].compact.join(' ')

                    button(name, @app.deck_id == deck['id']) { @app.select_deck(deck['id']) }
                end
            end

            HTML.div 'action-buttons' do
                HTML.span 'count', text: @app.cards.size.to_s

                button(@app.locale['compact'], @app.compact) { @app.toggle_compact }

                button(@app.locale['print']) { Window.print }
            end
        end
    end

    def initialize(app)
        @app = app
    end

    def button(text, selected = false, &action)
        HTML.div 'button', ('selected' if selected), text: text do
            on(:click, &action)
        end
    end
end
