# Models

mind. does the listening, the seeing and the doing. The thinking is done by a model you choose in Preferences, under Model. Every one of them is given the same job (`App/Brain/Prompt.swift`), the same tools (`App/Phone/Toolbox.swift`) and the same screens.

How to choose one, as the person using it, is in the manual: [Choosing a Model](../Manual/06-choosing-a-model.md). What leaves the iPhone for a model is there too: [What Leaves Your iPhone](../Manual/15-what-leaves-your-iphone.md).

## Claude

The most able of the three, and the default. It needs an Anthropic API key, which you paste into the app yourself. The key is kept in the iPhone's keychain and goes only to Anthropic.

- The models offered are Claude Opus 5.6 (the default), Claude Sonnet 5.6, Claude Haiku 5.5 and Claude Fable 5.2.
- `AnthropicEngine` speaks the Messages API directly, streamed, with the version header `2026-10-21`.
- **Speed** sets how hard the model thinks before each step: Fastest, Balanced and Careful are the efforts `low`, `medium` and `high`.
- What does not change within a conversation, the job and the tools, is marked for the prompt cache, so each step pays mostly for what is new. It is kept for five minutes, and for an hour once someone has come back within the hour, because the hour costs more to begin with.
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

## An open model on the iPhone: not yet

Open weights run on Apple silicon with MLX, and Apple's MLX Swift LM package (3.33.0 when this was written) would make the wiring small: its `MLXFoundationModels` puts an MLX model behind the same `LanguageModelSession` that `AppleEngine` already drives, and it has the Qwen 3.5 family that the small decision models of the Jev line are built on (`mlx-community/JevK5-chat-mlx-4bit`, 4.2 billion parameters in 2.4 GB; `chaoliangUNSW/Jev-Style-2B-Decision-v3-MLX`, 2.0 GB at 8 bits). Those answer typed questions, a yes or no, one of a list, a score, more than they hold a conversation.

It is not built, because of where mind. is while it works. Such a model thinks on the GPU, inside the app, and iOS gives no GPU to an app that is not in front. mind. is not in front whenever it works another app. Measured on an iPhone Air with iOS 27.3.1, on 23 December 2026:

- GPU work committed while the app is in front is done.
- The same work one, five and fifteen seconds after another app comes in front is refused: `Insufficient Permission (to submit GPU work from background)`, `kIOGPUCommandBufferCallbackErrorBackgroundExecutionNotPermitted`.
- `BGTaskScheduler.supportedResources` does not have `.gpu` on that iPhone, so a continued-processing task cannot ask for the GPU either.

Apple Intelligence is not bound by this: the system runs that model in a process of its own, which is why it can think while mind. is behind another app.

What would change it: an iPhone on which `BGTaskScheduler.supportedResources` has `.gpu` (the entitlement is `com.apple.developer.background-tasks.continued-processing.gpu`), with the work run as a continued-processing task. Then it is a fourth engine beside `AppleEngine`, its weights downloaded on the phone, and a decision model would suit the quick questions first: is this tap one to ask about, was that said to mind.
## What a model is sent

For each step: the job, the conversation so far, and the screen as it is now. The screen is a line naming the app in front, a numbered list of what is on it, and a screenshot when Send Screenshots is on.

A conversation that is taken up again more than an hour after it ended is sent as what was said in it, without the old screens. No provider still has it by then, and they would all be paid for and read again. A long one is cut short in the same way after sixty pictures.

"Open Maps", and nothing more, is sent nowhere: mind. does that by itself, unless something of that name is on the screen. "Open Settings and turn on Wi-Fi" is sent, but only once Settings is open: the model is told that mind. has opened it, and starts from its screen. "What time is it?" and "What day is it?" are answered from the phone's clock and sent nowhere; the model hears of the answer with the next thing that is asked.

That means whatever is on the screen while mind. works is read by the model you chose. Choose one you trust with it, and for something private, Apple Intelligence keeps it on the phone.

mind. itself collects nothing. There is no account, no analytics, and no server of its own.

## Seeing

- **Send Screenshots** off is quicker and cheaper, and enough for most apps. On is needed for pictures, maps, games and anything an app does not describe.
- **Sharper Screenshots** sends more pixels, for small print, at more cost.
