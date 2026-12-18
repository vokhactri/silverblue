# silverblue &nbsp; [![bluebuild build badge](https://github.com/vokhactri/silverblue/actions/workflows/build.yml/badge.svg)](https://github.com/vokhactri/silverblue/actions/workflows/build.yml)

Personal Fedora Silverblue (GNOME) image built with [BlueBuild](https://blue-build.org), based on `ghcr.io/ublue-os/silverblue-main:45`.

## Installation

> [!WARNING]  
> [This is an experimental feature](https://www.fedoraproject.org/wiki/Changes/OstreeNativeContainerStable), try at your own discretion.

To rebase an existing atomic Fedora installation to the latest build:

- First rebase to the unsigned image, to get the proper signing keys and policies installed:
  ```
  bootc switch ghcr.io/vokhactri/silverblue:latest
  ```
- Reboot to complete the rebase:
  ```
  systemctl reboot
  ```
- Then rebase to the signed image, like so:
  ```
  bootc switch --enforce-container-sigpolicy ghcr.io/vokhactri/silverblue:latest
  ```
- Reboot again to complete the installation
  ```
  systemctl reboot
  ```

The `latest` tag will automatically point to the latest build. That build will still always use the Fedora version specified in `recipes/index.yml`, so you won't get accidentally updated to the next major version.

## Removing Homebrew from older installs

Older builds of this image set up Homebrew in `/var/home/linuxbrew`. The image no longer ships it, but rebasing doesn't touch `/var`, so the old prefix stays. While it's there, zsh still adds `brew` to `PATH`, and its old CLIs come before the ones chezmoi installs in `~/.local/bin`. After rebasing to a build without Homebrew, remove it once:

```bash
sudo rm -rf /var/home/linuxbrew /var/lib/homebrew /var/cache/homebrew /etc/.linuxbrew
rm -rf ~/.cache/Homebrew
```

Homebrew also installed T3 Code as an AppImage in `~/Applications`, with a launcher in `~/.local/share/applications` that hides the one the image ships. Remove both so the menu opens the image's T3 Code, then open it once so it points the `t3` command at the new install:

```bash
rm -f ~/Applications/"T3 Code.AppImage" ~/.local/share/applications/t3code.desktop
```

## ISO

If build on Fedora Atomic, you can generate an offline ISO with the instructions available [here](https://blue-build.org/how-to/generate-iso/#_top). These ISOs cannot unfortunately be distributed on GitHub for free due to large sizes, so for public projects something else has to be used for hosting.

## Verification

These images are signed with [Sigstore](https://www.sigstore.dev/)'s [cosign](https://github.com/sigstore/cosign). You can verify the signature by downloading the `cosign.pub` file from this repo and running the following command:

```bash
cosign verify --key cosign.pub ghcr.io/vokhactri/silverblue
```
