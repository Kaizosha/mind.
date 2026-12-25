# Choosing a Model

mind. does the listening, the seeing and the doing. The thinking is done by a model you choose, in Preferences, under Model. Every one of them is given the same job, the same tools and the same screens.

| | Claude | A server | Apple Intelligence |
|---|---|---|---|
| What it takes | An Anthropic API key | An address, a model's name, a key if it wants one | An iPhone that runs Apple Intelligence |
| Where it thinks | At Anthropic | Wherever the server is | On the iPhone |
| What it costs | Charged to your own account by Anthropic | Whatever the server costs | Nothing |
| Sees screenshots | Yes | If the model can | No |

## Claude

The most able of the three, and the one mind. comes set to. Paste an API key into the app yourself. Get an API Key, beside the field, opens the page at platform.claude.com where one is made. The key is kept in the iPhone's keychain and goes only to Anthropic.

- The models offered are Claude Opus 5.6, which it comes set to, Claude Sonnet 5.6, Claude Haiku 5.5 and Claude Fable 5.2.
- If Claude declines a request, another Claude model is asked in its place.
- Claude Opus 5.6 needs 30-day data retention on the account.

## A server

Any server that speaks OpenAI's chat completions with tools: OpenAI, OpenRouter, Gemini's compatible address, or Ollama on a computer on your network. Give its address up to its `/v1`, a key if it wants one, and the model's name. Look Up Models asks the server what it has.

- A plain-HTTP address is allowed only for a computer on your own network. Anything else has to be HTTPS.
- Tell It How Hard to Think sends your choice of Speed to the server. It is off until you turn it on, since a server that does not know it may refuse the request.

## Apple Intelligence

The model iOS keeps on the iPhone. It needs no key and no network, costs nothing, and what it reads never leaves the phone.

- It is far smaller than Claude: quick at short, plain tasks, and wrong more often on long ones.
- It does not see pictures. It works from the list of what is on the screen.
- It is kept to twenty steps in one piece of work.
- It needs an iPhone that runs Apple Intelligence, with Apple Intelligence switched on. The Model page says which of those is missing.

## Speed

Fastest, Balanced or Careful: how hard the model thinks before each step. Fastest thinks least. Choose Careful for tasks that keep going wrong. Apple Intelligence has neither Speed nor Seeing.

## Seeing

- **Send Screenshots.** The model always gets a list of what is on the screen. A screenshot lets it see pictures and layout as well. Off is quicker and cheaper, and enough for most apps. On is needed for pictures, maps, games and anything an app does not describe. Turn it off for a model that cannot see.
- **Sharper Screenshots** sends more pixels, for small print. They cost four times as much to read.

The Model page also says how many tokens the conversation has used, once it has used any.

What a model is sent, step by step, is in [What Leaves Your iPhone](15-what-leaves-your-iphone.md). How each one is spoken to is in [Docs/MODELS.md](../Docs/MODELS.md).

Next: [Asking](07-asking.md)
