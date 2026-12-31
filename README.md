# Claude Code recovery on a new PC

Windows 11, signed in, internet on. Open PowerShell, paste this line, press Enter:

```powershell
irm https://raw.githubusercontent.com/mrdtrmt-tixko/cli-restore/main/restore.ps1 | iex
```

Have at hand: the GitHub password with its second factor, the passphrase of the key bundle, a Claude login.

Answer 4 things, in this order:

1. **GitHub**: the window shows a code. Press Enter, the browser opens. Sign in as the owner of the private repo and type the code.
2. **Passphrase of the key bundle**: type it, press Enter.
3. **Windows question**: Yes, once.
4. **Claude**: the browser opens, sign in. Any Claude account works.

Finished: Claude starts by itself in the work folder and answers "director status". Type the next job.

If it stops before the passphrase question, paste the line again. After it, type `recovery claude`.

This repo holds the first step only. Everything else comes from a private repo after the sign-in.
