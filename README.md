# Floating Translate

**Floating Translate** is a KOReader plugin that replaces the standard full-screen translation window with a compact floating card, designed to match the look and feel of [Floating Dictionary](https://github.com/DisastrousPatience83/Floating-Dictionary.koplugin).

Select a word or passage and a floating card appears with its translation, translation engine indicator, and configurable action buttons such as **Highlight**, **Copy**, **Fulltext search**, **Wikipedia**, and **Save for review**.

The plugin works with **any target language** configured in KOReader and supports **Google Translate** (KOReader's built-in translator), **DeepL**, and **Gemini** (for natural literary translations), with automatic fallback between engines and automatic RTL layout detection when needed.

> **Disclosure:** This plugin's code is based on [Floating-Dictionary.koplugin](https://github.com/DisastrousPatience83/Floating-Dictionary.koplugin) by DisastrousPatience83 and was written with AI assistance.

**Current version: 1.0.0**

---

## Table of Contents

1. [Features](#features)
2. [Requirements](#requirements)
3. [Installation](#installation)
4. [First Steps](#first-steps)
5. [Changing the Target Language](#changing-the-target-language)
6. [Translation Engines & API Keys](#translation-engines--api-keys)
7. [Settings Reference](#settings-reference)
8. [Popup Styles](#popup-styles)
9. [Action Buttons & Custom Icons](#action-buttons--custom-icons)
10. [Troubleshooting](#troubleshooting)
11. [Credits](#credits)

---

## Features

- **Floating translation card** instead of KOReader's standard full-screen translation dialog.
- **Three popup styles:** Classic, Kobo, and Kindle — designed to visually match [Floating Dictionary](https://github.com/DisastrousPatience83/Floating-Dictionary.koplugin).
- **Multiple translation engines:**
  - **Google Translate** (uses KOReader's default translator — no API key required).
  - **DeepL** (supports both Free `:fx` and Pro API keys).
  - **Gemini** (uses `gemini-3.5-flash-lite` with a literary book-translation prompt).
- **Automatic fallback chain:** if Gemini fails or hits a quota limit, the plugin automatically falls back to DeepL (if configured) and then to Google Translate. If DeepL fails, it falls back to Google Translate.
- **Easy API key setup:** enter keys via KOReader's settings menu or place them in an optional `apikeys.lua` file inside the plugin folder so you don't have to type them on an e-reader.
- **Multi-language & RTL support:** uses KOReader's configured target language and automatically switches to right-to-left alignment for RTL scripts (such as Hebrew and Arabic).
- **Configurable action buttons:** Highlight, Copy, Fulltext search, Wikipedia, and Save for review (Vocabulary Builder).
  - Show or hide buttons.
  - Reorder buttons.
  - Rename button labels.
  - Assign custom SVG icons (automatically reuses icons from `Floating-Dictionary.koplugin` if installed alongside).
- **Appearance controls:** customize preview font, popup style, popup position, card height, font size, border thickness, border darkness, and original text header visibility.

---

## Requirements

- A device running **KOReader** (Kindle, Kobo, Android, Linux, etc.).
- An active **internet connection** for translations and Wikipedia lookups.
- **Optional:** A **Gemini** or **DeepL** API key if you want to use those engines instead of Google Translate.
- **Optional:** KOReader's **Vocabulary Builder** plugin if you want to use the **Save for review** button.

---

## Installation

1. Download the latest release ZIP from the repository's **Releases** page.
2. Unzip the downloaded archive.
3. You should get a folder ending in `.koplugin` containing `main.lua` and `_meta.lua`.
4. Copy the `.koplugin` folder into the `plugins` directory of your KOReader installation:
   - **Kindle:** `koreader/plugins/`
   - **Kobo:** `.adds/koreader/plugins/`
   - **Android:** the `plugins` folder inside your KOReader data directory
5. Restart KOReader.
6. Open a book and go to the main menu settings section — you should see **Floating Translate**.

---

## First Steps

After installation:

1. Set your preferred translation target language in KOReader's built-in Translator settings (see [Changing the Target Language](#changing-the-target-language)).
2. Open a book, select a word or sentence, and tap **Translate** (or trigger translation via your configured gesture).
3. The Floating Translate card should appear.
4. Open the KOReader menu and go to **Settings > Floating Translate**.
5. Make sure **Enable Floating Translate** is turned on.
6. Choose your **Translation engine** (Google Translate works out of the box).
7. Pick your preferred **Popup style** (**Classic**, **Kobo**, or **Kindle**).
8. Go to **Buttons shown in preview** to customize which action buttons appear on the card.

---

## Changing the Target Language

### Standard Setup (No Code Changes Needed)

Floating Translate automatically reads KOReader's built-in **Translate to** language (`translator_to_language`) and passes it to Google Translate, DeepL, and Gemini.

To change the target language:

1. Open KOReader's top menu and go to the **Tools** (wrench/screwdriver) tab (or **Search > Translate**).
2. Open **Translate** settings and set **Translate to** to your desired language (e.g., English, Spanish, French, German, Japanese, etc.).

### Optional Code Customizations in `main.lua`

The plugin was originally configured with Hebrew (`"he"`) as its fallback default. If you want to customize the code for another language:

1. **Change the fallback language (if KOReader has no target language set):**
   In `main.lua`, replace `"he"` with your language code (for example `"es"`, `"fr"`, `"de"`, `"en"`) in:
   - `FloatingTranslate:getTargetLang()` (line ~899):
     ```lua
     return G_reader_settings:readSetting("translator_to_language") or "en"
     ```
   - `translateDeepL()` (line ~332) and `translateGemini()` (line ~353):
     ```lua
     local lang = (target_lang or "en"):upper()
     ```

2. **DeepL regional language codes (optional):**
   `translateDeepL()` automatically converts KOReader's 2-letter code to uppercase (e.g., `fr` → `FR`, `de` → `DE`). If you want a specific DeepL regional variant such as `EN-US`, `EN-GB`, or `PT-BR`, you can map it in `translateDeepL()` right after line ~333:
   ```lua
   if lang == "EN" then lang = "EN-US" end
   if lang == "PT" then lang = "PT-BR" end
   ```

3. **Customize the Gemini prompt (optional):**
   In `translateGemini()` (lines ~353–361), you can map your language code to a full language name and adjust the system prompt (for example, removing the Hebrew niqqud instruction if you don't need it):
   ```lua
   local lang_name = target_lang or "en"
   local sys_prompt = "You are a literary book translator into natural, fluent " .. lang_name .. ". "
       .. "Output ONLY the translation. Never add notes, explanations, alternatives, or parentheses. "
       .. "If the excerpt is an incomplete fragment or cut off mid-sentence, translate ONLY the exact words given as a fragment — never guess or complete missing words and never ask for more text."
   ```

---

## Translation Engines & API Keys

### Google Translate (Default)

Uses KOReader's built-in translator and target language setting. No API key is needed.

### DeepL

Supports both **DeepL Free** (keys ending with `:fx`) and **DeepL Pro** keys. The plugin automatically selects the right endpoint (`api-free.deepl.com` or `api.deepl.com`).

### Gemini

Uses the `gemini-3.5-flash-lite` model with a prompt tuned for natural, fluent literary translation without notes or explanations.

### How to Set Your API Keys

You have two options:

1. **Inside KOReader:** go to **Floating Translate > Translation engine > Set DeepL API key / Set Gemini API key**.
2. **Using `apikeys.lua` (recommended on e-ink devices):** copy `apikeys.sample.lua` to `apikeys.lua` inside the plugin folder and paste your keys:

```lua
return {
    gemini = "YOUR_GEMINI_API_KEY",
    deepl  = "YOUR_DEEPL_API_KEY",
}
```

Keys saved in KOReader's settings menu take precedence over `apikeys.lua`.

### Fallback Behavior

- **Gemini selected:** Gemini → DeepL (if key is set) → Google Translate.
- **DeepL selected:** DeepL → Google Translate.
- **Google Translate selected:** Google Translate only.

When a fallback is used, the card footer/meta label indicates it (e.g., `DeepL (Fallback)` or `Google Translate (Fallback)`).

---

## Settings Reference

The plugin adds a **Floating Translate** entry under KOReader's settings menu.

### Enable Floating Translate

Turns the floating translation card on or off. When disabled, KOReader falls back to its standard translation dialog.

### Translation Engine

Choose between:
- **Google Translate (KOReader default)**
- **DeepL (API key)**
- **Gemini (API key)**

Includes options to set your **DeepL** and **Gemini** API keys.

### Preview Font

Overrides the font family used inside the floating card. Defaults to your current book font.

### Popup Style

Choose between **Classic**, **Kobo**, and **Kindle**.

### Popup Position

Controls where the card appears:
- **Near word:** positioned close to the selected text (above or below depending on screen position).
- **Screen edge:** docked to the top or bottom edge of the screen.

The **Kindle** style always uses **Screen edge** positioning.

### Card Height

Sets the maximum height of the card as a percentage of the screen (20%–70%, default 35%).

### Popup Font Size

Controls the font size inside the card (12–38, default 18).

### Popup Border Thickness & Darkness

Adjusts the card border thickness (`0–10`) and darkness (`0%–100%`).

### Buttons Shown in Preview

Show/hide, reorder, rename, or assign custom SVG icons to the card's action buttons.

### Show Original Text Header

Toggles display of the truncated source text (up to the first 3 words) at the top of the card.

---

## Popup Styles

All three styles display the same translation and actions; only the layout changes.

- **Classic:** Rounded floating card with the source header and engine label at the top, and full-width evenly spaced action buttons in the footer.
- **Kobo:** Sharp-cornered card with the translation body above the engine label and compact, left-aligned footer buttons.
- **Kindle:** Full-width panel docked to the screen edge with a single edge border, the engine label at the bottom, and action buttons displayed as a row of top tabs next to **Translate**.

---

## Action Buttons & Custom Icons

Open **Floating Translate > Buttons shown in preview** to manage:

- **Highlight** — highlights the selected text in the book.
- **Copy** — copies the selected source text to the clipboard.
- **Fulltext search** — searches the book for the selected text.
- **Wikipedia** — looks up the selected text on Wikipedia.
- **Save for review** — sends the selected text to KOReader's Vocabulary Builder.

To use custom icons, place `.svg` files in a `floatingdictionary-images/` folder inside the plugin directory. If you already have `Floating-Dictionary.koplugin` installed, Floating Translate will automatically detect and reuse its icon folder.

---

## Troubleshooting

- **Translation fails with an HTTP error:** Make sure Wi-Fi is connected and that your API key has no leading/trailing spaces. If using Gemini or DeepL, the plugin will automatically fall back to Google Translate when possible.
- **Wrong target language:** Floating Translate uses KOReader's configured translation target language (`translator_to_language`). See [Changing the Target Language](#changing-the-target-language) to update it.
- **Save for review says Vocabulary Builder is not enabled:** Enable the built-in **Vocabulary Builder** plugin in KOReader's Plugin Management menu.

---

## Credits

- Based on [Floating-Dictionary.koplugin](https://github.com/DisastrousPatience83/Floating-Dictionary.koplugin) by **DisastrousPatience83** — including its architecture, popup styles (Classic / Kobo / Kindle), and button configuration system.
- Written with AI assistance.