require 'lib/view/html'
require 'lib/view/view'

require_relative 'card'

class CardsView
    include View

    draw do
        HTML.div 'cards-view' do
            @app.cards.each do |card|
                CardView(card)
            end
        end
    end

    def initialize(app)
        @app = app
    end
end
