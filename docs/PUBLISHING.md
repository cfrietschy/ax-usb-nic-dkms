# GitHub publication checklist

The repository is designed for public, downloader-only publication. It must not
be used to distribute the ASIX archive, extracted ASIX source, or generated
Debian packages.

## Suggested repository metadata

- Name: `ax-usb-nic-dkms`
- Description: `Downloader-only Debian DKMS packaging for the ASIX AX88179A vendor driver`
- Visibility: Public
- Topics: `asix`, `ax88179a`, `debian`, `dkms`, `linux-kernel`, `proxmox`,
  `proxmox-backup-server`, `usb-ethernet`
- Releases: documentation and tags only; never attach generated packages or
  vendor material

Create an empty GitHub repository without adding a README, license, or
`.gitignore`, then add the remote and push:

```bash
git remote add origin git@github.com:OWNER/ax-usb-nic-dkms.git
git push --set-upstream origin main
```

Replace `OWNER` with the chosen personal account or organization. Inspect
`git remote -v` before pushing.

## Repository settings after creation

1. Enable GitHub Actions and keep the workflow token at read-only defaults.
2. Enable private vulnerability reporting under **Settings → Security →
   Advanced Security**.
3. Enable Dependabot alerts and security updates.
4. Protect `main`: require pull requests, require conversation resolution, and
   require all Debian, Proxmox 7.0, Actionlint, and Gitleaks checks after their
   first run.
5. Prevent force pushes and branch deletion on `main`.
6. Review the About description and public topics before publishing the URL.
7. Create the issue labels `bug` and `upstream` used by the issue forms.
8. Confirm that Actions contains no uploaded `.deb`, archive, or extracted
   source artifact.

Before the first push, run:

```bash
git status --short --branch
git log --all --format='commit=%H author=%an <%ae> committer=%cn <%ce>'
git ls-files
gitleaks git --redact=100 --no-banner --verbose --log-opts='--all' .
gitleaks dir --redact=100 --no-banner --verbose .
```

The committed author identity is intentionally project-generic. Local or global
Git configuration is not part of the repository, but future commits should use
a GitHub noreply address if personal email disclosure is not desired.
