# Self-Contained Apps

An app uses nothing outside its own folder but the repo's shared `data/`.

## The Rule

- List each app's folder in `.apps`, the repo's top as `.`.
- Give each app its own lockfile, toolchain pin and scripts, in its `bin/`,
  or `bin/_root/` for `.`.
<!-- audited: 7936cc2d2f46 -->
