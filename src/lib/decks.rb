require 'yaml'

module Decks
    extend self

    # Project folder: the data (cards, guide, locales) is outside src.
    ROOT = File.expand_path('../..', __dir__)

    LANGUAGES = ['it', 'en']

    def language(language)
        LANGUAGES.include?(language) ? language : LANGUAGES.first
    end

    def locale(language)
        load_yaml("locales/#{language}.yml")
    end

    # Each deck is a folder in cards: deck.yml has kind, order and icon,
    # <language>.yml has the name and the card texts.
    def all(language)
        decks = Dir[File.join(ROOT, 'cards', '*', 'deck.yml')].map do |path|
            id = File.basename(File.dirname(path))

            deck = load_yaml("cards/#{id}/deck.yml")
            texts = load_yaml("cards/#{id}/#{language}.yml")

            deck.merge(
                'id' => id,
                'name' => texts['name'],
                'milestones' => texts['milestones'] || {},
                'elements' => texts['elements'] || {}
            )
        end

        decks.sort_by { |deck| [deck['order'] || Float::INFINITY, deck['id']] }
    end

    def guide(language)
        File.read(File.join(ROOT, 'guide', "#{language}.adoc"), encoding: 'UTF-8')
    end

    def load_yaml(path)
        YAML.safe_load(File.read(File.join(ROOT, path), encoding: 'UTF-8'))
    end
end
