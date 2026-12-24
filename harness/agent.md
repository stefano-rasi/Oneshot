# Playing the Simulator as an agent

The Simulator (`/harness`) has two seat types for outside agents: **Copilot** (GitHub Copilot agent mode) and **Cline** (Cline in VS Code, for example with a local LM Studio model). When a game reaches such a seat, the harness writes the decision to `harness/games/agent/<id>.request.json` and waits (15 minutes by default, `AGENT_TIMEOUT` in `.env` to change it) for the answer in `<id>.answer.json`. Without an answer in time, a random legal move is played and the miss is shown in the game log.

## Before you start

- The app is running (`start.bat`, or `bundle exec rake start`), a game with your seat type was created at `/harness`, and **Chapter** or **Game** was pressed on its page, so it runs in the background. **Step** waits for you inside the browser request, so prefer Chapter or Game.
- Run commands from the project root. If `ruby` is not found, Ruby is installed but this terminal started before it was added to PATH: restart VS Code.

## The loop

1. Run `ruby harness/agent.rb next --seat copilot` (Cline uses `--seat cline`; leave `--seat` out to answer every agent seat). It waits up to 10 minutes for a decision and prints it: who you are, the story so far, your hand and the task. If accented text looks garbled in the terminal, read the request file it names instead.
2. The first time, read the rules file it names (`README.adoc` or `README.en.adoc`) up to the adult expansions. You do not need to read it again.
3. Decide as that player, following the task and the rules. Write the story text in the game's language, short (one to three sentences).
4. Write the answer to the path it prints, as one JSON object with exactly the fields it lists and nothing else: no Markdown, no comments. Example for a turn: `{"action": "play", "card": 2, "title": "", "text": "Aiko opens the letter..."}`.
5. Go back to step 1. Stop when `next` reports that no decision is waiting, and tell the user how the game went (the game page is `/harness/<game id>`).

## Rules for the agent

- Answer only through the answer file. Do not edit the game files in `harness/games`, the request files or the code.
- Several seats can be yours in the same game: each request says which player you are; answer each one as that player.
- An invalid answer is replaced with a random move; keep going with the next decision.
