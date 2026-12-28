# bang-mod-builds

Public CI twin of the private `bang-mod` repository, so GitHub Actions runs free.
Every push here runs the Bang-Mod tests through VISE's offline fake game
(`letilav0/VISE/.github/actions/mod-test`) and the strict Luau validator against the
1.0.2.1 native catalog.

The mod itself is `packages/bang_mod` (a VISE package). See
[packages/bang_mod/README.md](packages/bang_mod/README.md) for the mod's README, install steps and
controls.
