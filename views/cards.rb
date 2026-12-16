require 'lib/view/html'
require 'lib/view/view'

require_relative 'card'

class CardsView
    include View

    draw do
        HTML.div 'cards-view' do |element|
            @app.groups.each do |group|
                kind = group['kind']
                type = group['group'].tr('_', '-')

                HTML.section 'cards-group', kind, "#{kind}-#{type}" do
                    HTML.div 'cards-group-header' do
                        name = [group['deck']['icon'], group['deck']['name']].compact.join(' ')

                        HTML.span 'cards-group-deck', text: name
                        HTML.span 'cards-group-label', text: group['label']
                        HTML.span 'cards-group-count', text: group['cards'].size.to_s
                    end

                    HTML.div 'cards-group-cards' do
                        group['cards'].each do |card|
                            CardView(card)
                        end
                    end
                end
            end

            layout(element)
        end
    end

    def initialize(app)
        @app = app
    end

    def layout(element = self.element)
        element.classList.toggle('compact', @app.compact)
    end
end
