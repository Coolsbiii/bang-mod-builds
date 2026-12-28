# bang-mod-builds

Public CI twin of the private `bang-mod` repository, so GitHub Actions runs free.
Every push here runs the Bang-Mod tests through VISE's offline fake game
(`letilav0/VISE/.github/actions/mod-test`), the strict Luau validator against the
1.0.2.1 native catalog, a Windows smoke test of `pc.ps1`, and publishes
`Bang-Mod.zip` onto the `latest` release.

The mod itself is `packages/bang_mod` (a VISE package). See
[packages/bang_mod/README.md](packages/bang_mod/README.md) for the mod's README, install steps and
controls.

## Download the mod

<https://github.com/Coolsbiii/bang-mod-builds/releases/latest/download/Bang-Mod.zip>

Extract it into the Vodka Continued runner folder (the one with `vodka-continued.exe`) so that
`packages\bang_mod` sits there, then switch Bang-Mod on under **Mods**.

## Let the chat test on your PC (`pc.ps1`)

One line in PowerShell — nothing to download, no account, no app:

```powershell
irm https://raw.githubusercontent.com/Coolsbiii/bang-mod-builds/main/pc.ps1 | iex
```

It starts a tiny MCP server on 127.0.0.1 (shell, read/write files, list folders, screenshot,
mouse, keyboard, clipboard, open), puts a free https tunnel in front using Windows' own OpenSSH
client (pinggy.io or localhost.run; cloudflared is only the fallback), prints the URL and posts
it to the ntfy topic `coolsbiii-bangmod-pc` so the chat can pick it up without any copy-paste.
Keep the window open while the chat works; Ctrl+C stops it.
