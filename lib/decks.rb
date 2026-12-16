require 'yaml'

module Decks
    extend self

    ROOT = File.expand_path('..', __dir__)

    LANGUAGES = ['it', 'en']

    def language(language)
        LANGUAGES.include?(language) ? language : LANGUAGES.first
    end

    def locale(language)
        load_yaml("locales/#{language}.yml")
    end

    def all(language)
        load_yaml('cards/decks.yml').map do |deck|
            texts = load_yaml("cards/#{language}/#{deck['id']}.yml")

            deck.merge(
                'name' => texts['name'],
                'milestones' => texts['milestones'] || {},
                'elements' => texts['elements'] || {}
            )
        end
    end

    def load_yaml(path)
        YAML.safe_load(File.read(File.join(ROOT, path), encoding: 'UTF-8'))
    end
end
