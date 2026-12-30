<p align="center"><img src="images/banner.png" alt="FnVoice" width="100%"></p>

# FnVoice

Push-to-talk dictation for macOS. Hold the **Fn** key and speak: your words appear live in a small bubble at the bottom of the screen. Release, and the text is pasted where your cursor is. It lives in the menu bar and works in any app. *([Version française](README.fr.md))*

By default, FnVoice transcribes **on your Mac** with [TinyASR](https://github.com/dkaraush/tinyasr), the open model Telegram trained for its own apps. It is free, it works offline, and your voice never leaves the computer. If you prefer, you can switch to any online model on [OpenRouter](https://openrouter.ai), such as AssemblyAI Universal-3.5 Pro, and pay per minute of audio. FnVoice also learns the acronyms, names and jargon you use, so they stop being misspelled.

It is a fork of [Paseru/whisper](https://github.com/Paseru/whisper), which is no longer maintained. The original was renamed to avoid confusion with OpenAI's Whisper model.

## Install

### Download the app

1. Open the [Releases](../../releases/latest) page and download `FnVoice.zip`.
2. Unzip it and drag **FnVoice.app** into **Applications**.
3. The app is not signed by Apple. On first launch, right-click it, choose **Open**, and confirm. If macOS says the app is damaged, run this in Terminal:
   ```bash
   xattr -dr com.apple.quarantine /Applications/FnVoice.app
   ```

### Or build it

```bash
git clone https://github.com/MhmdEssB/fnvoice.git
cd fnvoice
bash build.sh --install
```

You need Apple's Command Line Tools (`xcode-select --install`) and [Rust](https://rustup.rs). The first build fetches TinyASR at a fixed commit, compiles it and unpacks its models. The Xcode project does not include the on-device engine: use `build.sh`.

### First launch

1. Click the FnVoice icon in the menu bar and open **Settings**.
2. Check the **spoken language**. TinyASR transcribes one language at a time and does not guess it. The models are inside the app, so there is nothing to download.
   An OpenRouter API key is optional. It is used for the online review, meeting summaries and online models. You can [create one here](https://openrouter.ai/keys). It starts with `sk-or-` and is stored in the macOS Keychain.
3. Allow **Microphone** (to record) and **Accessibility** (to paste the text). If you want to record meetings, also allow **System Audio Recording** when macOS asks for it.

To start FnVoice at login, add it in System Settings > General > Login Items.

Requirements: a Mac with Apple silicon (M1 or later) and macOS 14 (Sonoma) or newer. Recording a meeting with the computer's sound needs macOS 14.2 or newer. On-device transcription is free. Online models are billed by OpenRouter, for example about $0.45 per hour of audio for AssemblyAI Universal-3.5 Pro. The optional online review adds $0.04 to $0.68 per 1,000 dictations, depending on the model you pick. Each model's price is shown in Settings.

## Features

- **Live text while you speak.** Hold Fn and the bubble shows what is recognised as you go. Settled words are solid, words that may still change are paler. When you release, the model rereads the whole dictation, then the text is pasted. Press Fn again right away if you like: each dictation is pasted in order, into the app it was meant for. Using Fn for a shortcut (Fn + arrow, for example) cancels the dictation.
- **On-device by default.** TinyASR covers nine languages here: English, French, Spanish, German, Italian, Portuguese, Arabic, Turkish and Chinese. The model stays loaded in memory, so there is no wait when you press Fn.
- **Or any online model.** The OpenRouter model list and prices refresh on their own. With an online model you can pick the spoken language or let the model detect it, and long recordings are split automatically for models that limit audio length. There is no live text with online models.
- **Vocabulary that learns.** A word or acronym you dictate twice is added automatically. Open the history and click the pencil to fix a dictation: FnVoice keeps the corrected words and applies the fix next time ("N-A-S-A" becomes "NASA"). You can also add terms by hand, or pre-load some in `FnVoice/Helpers/SeedVocabulary.swift` before building.
- **Your vocabulary, on your Mac.** FnVoice gives your names and acronyms to TinyASR, which then recognises them more readily. Terms split into pieces are joined again after transcription ("post gress" becomes "PostgreSQL").
- **Optional online review.** Off by default. If you turn on "Also review online with my vocabulary", a small, fast model on OpenRouter rereads each dictation with your glossary, sorted by domain, and the recent dictations as context. It only replaces a word with a glossary term that sounds like it. A safety check rejects any other change, in which case only the local fixes are kept. The step adds about a second. You pick the model under "Review model" in Settings, each one shown with its price per 1,000 dictations, its speed and whether it is served with zero data retention. If the chosen model is unavailable, FnVoice falls back to the next one.
- **Meeting recording.** Records your microphone and the computer's sound (the other people in a call) together. The audio is cut into chunks of about 90 seconds, at silences, and four chunks are transcribed at a time. The result is a text file in `Documents/FnVoice Meetings`, with an optional summary of the discussion, decisions and actions at the top (this one goes through OpenRouter). You can set the language of the meeting in the menu while it is being recorded. If transcription fails, the recording is kept and the menu offers a retry.
- **Zero data retention, always on.** Whatever goes online (online transcription, proofreading and summaries) only goes through providers that keep neither your audio nor your text. Settings marks each model as compatible or "(incompatible)". Incompatible models are listed last, and choosing one makes OpenRouter refuse your dictations.
- **24-hour history.** Click a transcription to copy it. Entries are deleted after a day.
- **English and French.** The interface follows your system language.

## Privacy

- With the default on-device model, audio never leaves your Mac. With an online model, audio goes to OpenRouter and the provider of the model you chose. With the on-device model, dictation audio is never written to disk. With an online model, it is deleted from your Mac after transcription. Once a meeting is transcribed, its audio goes to the Trash, so you can still get it back if the text is not good.
- Zero data retention applies to every request: transcription, proofreading and meeting summaries.
- The vocabulary is stored locally. Its terms are only sent if you turn on the online review.
- Meeting transcripts are saved as text files in `Documents/FnVoice Meetings` on your Mac.
- The API key stays in the macOS Keychain.
- History and vocabulary are stored locally in `~/Library/Application Support/FnVoice/`.
- There is no telemetry. With the default settings, FnVoice makes no network connection at all.

## Contributing

Issues and pull requests are welcome.

## Licence

MIT. FnVoice is a fork of [Paseru/whisper](https://github.com/Paseru/whisper) (copyright 2024 Hyrak). See [LICENSE](LICENSE). The on-device engine is [TinyASR](https://github.com/dkaraush/tinyasr) by Telegram (Apache 2.0), which uses [Silero VAD](https://github.com/snakers4/silero-vad) (MIT).
