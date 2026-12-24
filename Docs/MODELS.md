# Models

mind. does the listening, the seeing and the doing. The thinking is done by a model you choose in Preferences, under Model. Every one of them is given the same job (`App/Brain/Prompt.swift`), the same tools (`App/Phone/Toolbox.swift`) and the same screens.

## Claude

The most able of the three, and the default. It needs an Anthropic API key, which you paste into the app yourself. The key is kept in the iPhone's keychain and goes only to Anthropic.

- The models offered are Claude Opus 5.6 (the default), Claude Sonnet 5.6, Claude Haiku 5.5 and Claude Fable 5.2.
- `AnthropicEngine` speaks the Messages API directly, streamed, with the version header `2026-10-21`.
- **Speed** sets how hard the model thinks before each step: Fastest, Balanced and Careful are the efforts `low`, `medium` and `high`.
- What does not change within a conversation, the job and the tools, is marked for the prompt cache, so each step pays mostly for what is new.
- If Claude declines a request, another Claude model is asked in its place (`fallbacks: "default"`).
- Claude Opus 5.6 needs 30-day data retention on the account.

## A server

Any server that speaks the chat-completions protocol: one of your own on your network, or a hosted one. Give its address, a key if it wants one, and the model's name; Look Up Models asks the server what it has.

- `ChatEngine` sends tools and, when pictures are on, the screenshot as an image.
- A plain-HTTP address is allowed only for a computer on your own network. Anything else has to be HTTPS.
- Speed is sent as `reasoning_effort` only when you switch that on, since servers that do not know it may refuse it.

## Apple Intelligence

The model iOS keeps on the iPhone. No key, no network, no cost, and what it reads never leaves the phone.

- It is far smaller than Claude: quick at short, plain tasks, and wrong more often on long ones.
- It does not see pictures. It works from the list of what is on the screen.
- `AppleBrief` cuts the work to its size: a shorter job, a shorter screen, and at most twenty steps.
- It needs an iPhone that runs Apple Intelligence, with Apple Intelligence switched on. The Model page says which of those is missing.

## What a model is sent

For each step: the job, the conversation so far, and the screen as it is now. The screen is a line naming the app in front, a numbered list of what is on it, and a screenshot when Send Screenshots is on.

That means whatever is on the screen while mind. works is read by the model you chose. Choose one you trust with it, and for something private, Apple Intelligence keeps it on the phone.

mind. itself collects nothing. There is no account, no analytics, and no server of its own.

## Seeing

- **Send Screenshots** off is quicker and cheaper, and enough for most apps. On is needed for pictures, maps, games and anything an app does not describe.
- **Sharper Screenshots** sends more pixels, for small print, at more cost.
