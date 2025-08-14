# MagicText: Shortcuts Manager

![License](https://img.shields.io/badge/license-MIT-blue.svg)

An elegant macOS utility to supercharge your typing with custom keyword-based text snippets.

## Features

- **Blazing Fast Replacement:** Type a short keyword, and MagicText instantly replaces it with your desired text, signature, or code block.
- **Menu Bar Access:** Quickly open the app or quit from a convenient menu bar icon.
- **Search & Filter:** Instantly find the snippet you're looking for with a built-in search bar.
- **Import/Export:** Easily back up your snippets to a file or import them on a new machine.
- **Privacy First:** MagicText processes all keystrokes locally on your device. Nothing is ever saved or sent to the cloud.

## How It Works

MagicText runs securely in the background, listening for your custom keywords. When it detects a match, it programmatically deletes the keyword and inserts your replacement text in any application on your Mac.

## Getting Started

### 1. Grant Accessibility Permissions

For MagicText to work, you must grant it Accessibility permissions. The app will guide you through this process on first launch.

1.  When prompted, click **"Open System Settings"**.
2.  In the Accessibility settings, click the **`+`** button.
3.  Navigate to your **Applications** folder and select **MagicText**.
4.  Ensure the switch next to MagicText is turned on.
5.  **Restart MagicText** for the changes to take effect.

### 2. Create Your First Snippet

1.  Open the MagicText window.
2.  Click the `+` button in the toolbar.
3.  In the `!keyword` field, type a short, memorable trigger (e.g., `!email`).
4.  In the larger text box, type the full text you want to replace it with.
5.  That's it! Now, go to any other app and type `!email`, and it will be replaced instantly.

## Installation

### Mac App Store

MagicText will be available on the Mac App Store soon.

### Build from Source

You can also build the app yourself using Xcode.

1.  Clone this repository:
    ```sh
    git clone https://github.com/ysalitrynskyi/magic-text.git
    ```
2.  Open the `MagicText.xcodeproj` file in Xcode.
3.  Press `Cmd+R` to build and run the application.

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.

## Credits

Developed by **Yevhen Salitrynskyi (YS Progress Inc.)**.
