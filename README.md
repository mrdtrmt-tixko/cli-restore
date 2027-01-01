# Claude Code recovery on a new PC

Windows 11, signed in, internet on. Open PowerShell, paste this line, press Enter:

```powershell
irm https://raw.githubusercontent.com/mrdtrmt-tixko/cli-restore/main/restore.ps1 | iex
```

Have at hand: the GitHub password with its second factor, the passphrase of the key bundle, a Claude login.

Answer 4 things, in this order:

1. **GitHub**: the window shows a code. Press Enter, the browser opens. Sign in as the owner of the private repo and paste the code with Ctrl+V: it is copied for you (typing it works too).
2. **Passphrase of the key bundle**: type it, press Enter. The letters are not shown. A typing mistake is asked again, up to 10 tries.
3. **Windows question**: Yes, once.
4. **Claude**: the browser opens, sign in. Any Claude account works.

Finished: Claude starts by itself in the work folder and answers "director status". Type the next job. If the run left something open, Claude first reads the restore log and finishes what it can. At its first start Claude may ask one more thing: go on with usage credits, or switch to the default model. Either answer works.

If it stops, at any point: press the Up arrow in PowerShell until the line is back, then Enter. It goes on with what is missing. No such line there: paste it again. From the passphrase question on, `recovery claude` does the same.

This repo holds the first step only. Everything else comes from a private repo after the sign-in.
