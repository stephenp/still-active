<p align="center">
  <img src="docs/images/icon.png" width="128" alt="Still Active icon">
</p>

<h1 align="center">Still Active</h1>

<p align="center">
  Keep your Windows remote desktop session awake from your Mac.<br>
  No more lock screens, and Teams keeps showing you as <b>Available</b>.
</p>

<p align="center">
  <a href="https://github.com/stephenp/still-active/releases/latest/download/StillActive.dmg"><b>⬇ Download for Mac (.dmg)</b></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/stephenp/still-active/releases/latest/download/StillActive.zip">Download .zip</a>
  &nbsp;·&nbsp;
  <a href="https://github.com/stephenp/still-active/releases">All releases</a>
</p>

<p align="center">macOS 13 Ventura or later · Apple Silicon and Intel · Free and open source</p>

---

<p align="center">
  <img src="docs/images/hero.png" alt="Still Active's menu in the Mac menu bar">
</p>

## What it does

Still Active is a small menu bar app. Every minute or so it sends an invisible key press (Control, by default) to **Windows App** (formerly Microsoft Remote Desktop). Windows treats it as normal keyboard input, so your remote PC doesn't go idle.

- **Nothing to install on the remote PC.** It runs entirely on your Mac.
- **Doesn't get in your way.** It sends keys in the background without switching windows. If you've used your keyboard or mouse recently, it skips the send because you're already active.
- **Works with other apps too.** Pick any running app as the target, such as Citrix, VMware Horizon, or Parallels.

## Install

1. **[Download StillActive.dmg](https://github.com/stephenp/still-active/releases/latest/download/StillActive.dmg)**, open it, and drag **Still Active** into **Applications**.
   <sub>Prefer a zip? [StillActive.zip](https://github.com/stephenp/still-active/releases/latest/download/StillActive.zip). Unzip it and move the app to Applications.</sub>
2. **Open it the first time.** The app isn't notarized by Apple yet, so macOS will block a normal double-click. Right-click the app in Applications and choose **Open**, then **Open** again.
   On macOS 15 or later, if there's no Open button, go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
3. **Allow Accessibility access** when asked (**System Settings → Privacy & Security → Accessibility** → turn on **Still Active**). The app needs it to send key presses. The menu bar icon shows a ⚠︎ until access is granted.

That's it. Look for the heartbeat icon in your menu bar. It's dimmed while paused.

## Using it

Click the heartbeat icon in the menu bar to:

| Setting | What it does |
|---|---|
| **Enabled** | Uncheck to pause, check to resume. |
| **Interval** | How often to send a key (30 seconds to 4 minutes, or a custom value). |
| **Random Jitter** | Varies each interval by a random amount so the presses don't land on a fixed rhythm. |
| **Key** | **Control** is the safe default. Avoid **Shift**: five presses in a row opens the Windows Sticky Keys prompt. **F15** doesn't reach Windows through the Mac remote desktop client. |
| **Target** | The app that receives the key press. Windows App is the default; choose any running app instead. If it quits, Still Active waits until it's running again. |
| **Delivery** | **Background** (default) never changes which window is in front. **Focus swap** is for apps that ignore background keys (see below). |
| **Launch at Login** | Start Still Active automatically when you log in. |

### If your session still locks: Focus swap

Windows App works with **Background** delivery. Some other remote desktop apps only accept keys while they're in front. If your session still locks, choose **Delivery → Focus swap**.

With Focus swap, Still Active briefly brings the target app forward, sends the key, and switches you straight back. Your keyboard and mouse pause for a fraction of a second while that happens. You'll get a warning first: a countdown next to the menu bar icon during the last minute, and a small bubble under the icon for the last 10 seconds. Click the bubble to dismiss it.

## FAQ

**Is this safe? What does it send?**
A single Control key press (or whichever key you choose), only to the app you've targeted. It doesn't read your screen, log your typing, or connect to the internet.

**Does my IT department see anything?**
To Windows, it looks like you pressed Control on your keyboard. Nothing runs on the remote machine. Check your company's policies before use.

**macOS keeps asking for Accessibility access again.**
This can happen after updating the app. In **System Settings → Privacy & Security → Accessibility**, select Still Active, click **–** to remove it, then reopen the app and grant access again.

**How do I uninstall it?**
Quit it from the menu bar icon's menu and drag **Still Active** from Applications to the Trash.

## Feedback

Found a bug or have an idea? [Open an issue](https://github.com/stephenp/still-active/issues).
Want to build it yourself or contribute? See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
