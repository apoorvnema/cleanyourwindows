# reports/ (private, git-ignored)

Everything in this folder except this file is ignored by git. It holds output for **your** machine:

```
reports/
  C-drive/   system drive: analysis reports, change log, backups made before changes
  D-drive/   data drive(s): one folder per drive letter
```

`scripts/Analyze-PC.ps1 -Drive X` writes `reports/X-drive/analysis-<COMPUTER>-<date>.md`.
These files contain your computer name, username, installed software and sometimes account emails,
so don't publish them.
