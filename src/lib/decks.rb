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

    # cards/decks.yml lists the decks in order with kind and icon;
    # cards/<deck>/<language>.yml has the name and the card texts.
    def all(language)
        load_yaml('cards/decks.yml').map do |deck|
            texts = load_yaml("cards/#{deck['id']}/#{language}.yml")

            deck.merge(
                'name' => texts['name'],
                'milestones' => texts['milestones'] || {},
                'elements' => texts['elements'] || {}
            )
        end
    end

    # The cards of the decks, grouped by deck and by stage or type.
    def groups(decks, locale)
        stages = locale['stages'].keys

        decks.flat_map do |deck|
            milestones = deck['milestones'].map do |stage, texts|
                group(deck, 'milestone', stage, locale['stages'][stage], texts, stages.index(stage) + 1, stages.size)
            end

            elements = deck['elements'].map do |type, texts|
                group(deck, 'element', type, locale['types'][type], texts)
            end

            milestones + elements
        end
    end

    def group(deck, kind, group, label, texts, step = nil, steps = nil)
        cards = texts.map do |text|
            {
                'deck' => deck,
                'kind' => kind,
                'group' => group,
                'label' => label,
                'text' => text,
                'step' => step,
                'steps' => steps
            }
        end

        {
            'deck' => deck,
            'kind' => kind,
            'group' => group,
            'label' => label,
            'cards' => cards
        }
    end

    # An AsciiDoc document with one file per language, like guide/it.adoc.
    def document(name, language)
        File.read(File.join(ROOT, name, "#{language}.adoc"), encoding: 'UTF-8')
    end

    def load_yaml(path)
        YAML.safe_load(File.read(File.join(ROOT, path), encoding: 'UTF-8'))
    end
end
