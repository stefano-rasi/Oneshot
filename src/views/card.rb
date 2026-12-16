require 'lib/view/html'
require 'lib/view/view'

class CardView
    include View

    draw do
        kind = @card['kind']
        group = @card['group'].tr('_', '-')

        HTML.div 'card', kind, "#{kind}-#{group}" do
            HTML.div 'card-header' do
                HTML.span 'card-label', text: @card['label']

                if @card['step']
                    HTML.span 'card-steps' do
                        @card['steps'].times do |index|
                            HTML.span 'card-step', ('done' if index < @card['step'])
                        end
                    end
                end

                HTML.span 'card-icon', text: @card['deck']['icon'] if @card['deck']['icon']
            end

            HTML.div 'card-body' do
                HTML.div 'card-title', text: @card['text']
            end

            HTML.div 'card-footer' do
                HTML.span 'card-deck', text: @card['deck']['name']
            end
        end
    end

    def initialize(card)
        @card = card
    end
end
