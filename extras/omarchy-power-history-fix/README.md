# Omarchy power history chart fix (optional)

Omarchy 4.6.1's hourly battery chart smears awake-hour drain across suspend
gaps and reports sleep drain as screen-on usage. These are local fork copies of
the `omarchy.battery` service and `omarchy.power` panel for Omarchy 4.6.1.

## Install

```bash
cp -a local.battery local.power ~/.config/omarchy/plugins/
omarchy plugin enable local.battery
omarchy plugin enable local.power
omarchy plugin disable omarchy.battery
omarchy plugin disable omarchy.power
```

`usage-fixed.json` / `usage-orig.json` are example/backfilled battery history
files from the test machine; they are not needed for installation.

## Notes

- Only install on Omarchy 4.6.1 (or re-check the diffs against `/usr/share/omarchy/shell/plugins/`).
- These are local forks and will not automatically track upstream plugin changes.
- Revert: disable the `local.*` plugins, remove them, and re-enable `omarchy.battery` / `omarchy.power`.
- The modified service still records hourly `from` (first observed level) and
  spreads suspend drops across the hours they actually spanned.
