# Security policy

## Supported version

Security fixes are applied to the latest stable release of PhoneBox Keyboard Add-on. The current published release is **1.5.5**. Users should update from the official GitHub Releases page and avoid packages obtained from mirrors or third-party sources.

## Reporting a vulnerability

Please do not publish exploitable details in a public issue. Contact the repository owner privately through GitHub's **Report a vulnerability** feature, including reproduction steps, affected version, impact and (when possible) a minimal proof of concept. Do not include real user data, access tokens or private configuration files in a report.

## Security design and boundaries

### Local settings service

- The settings server binds to IPv4 loopback only (127.0.0.1) and listens on one available port from 47831 through 47851; it does not bind to a LAN interface.
- Every process start creates a cryptographically random 256-bit session token. The token is embedded in the settings HTML response and is required in the X-PhoneBox-Token header for all /api/ requests. Comparison is performed in constant time.
- Requests must use the exact expected Host. A supplied Origin must match the local settings origin. Fetch Metadata accepts same-origin requests; Sec-Fetch-Site: none is accepted only for a top-level GET navigation to / or /settings.
- POST API requests require Content-Type: application/json. The server rejects duplicate headers, Transfer-Encoding and Expect, limits headers to 16 KiB and bodies to 64 KiB, allows at most 16 concurrent clients, and applies a 10-second request-read timeout.
- The unauthenticated GET /health route is intentionally minimal and read-only. It reports only that the process is running and its version so the updater can verify startup; it does not return settings, logs or other user data.
- **Threat-model limitation:** the session token and browser-origin checks help prevent cross-origin websites from using the local settings API. They are not authentication against malicious software already running as the same Windows user. Such software may be able to inspect the page, access the process or otherwise obtain/use the token. The add-on does not claim isolation from other same-user processes.

### PhoneBox communication

- The PhoneBox destination is restricted to a loopback HTTP URL. Its port is configurable, but the client calls only fixed API paths, disables proxy use and does not follow redirects.
- The application does not expose a LAN listener, accept remote configuration commands, or add a cloud account or telemetry endpoint.
- The process runs as the current user and does not request administrator privileges.

### Automatic updates and release authenticity

- Version 1.5.4 and later require the official signed package, SHA256SUMS.txt and SHA256SUMS.txt.sig. The application verifies an RSA-PSS/SHA-256 signature over the exact checksum-manifest bytes using the public key embedded in the updater, and then checks the downloaded package SHA-256.
- Downloads have explicit size limits. Redirects are accepted only over HTTPS to allowlisted GitHub release-asset hosts. The package validator rejects unexpected or duplicate ZIP entries, unsafe paths, excess expanded content, missing or extra files, and mismatches against the internal SHA-256 manifest.
- The PowerShell update helper validates the exact per-user installation path, rejects a reparse-point installation directory, stages both executables and checks their product versions before replacement, then checks the new process through /health.
- The private signing key must never be committed to the repository or included in public artifacts. The GitHub Actions secret PHONEBOX_UPDATE_SIGNING_PRIVATE_KEY must contain the RSA private key corresponding to the public key embedded in the application; the release workflow checks that the pair matches before signing.
- **One-time compatibility caveat:** the 1.5.4 release also publishes a byte-identical ZIP under the legacy name so an installed 1.5.3 updater can find it. That old updater validates only the SHA-256 entry and does not verify the new RSA-PSS signature. Therefore, the first upgrade from 1.5.3 retains the old updater's trust limitation. Once 1.5.4 is installed, later updates require the signed format. The legacy ZIP alias must not be published from 1.5.5 onward.

### Package-folder removal

Optional removal of the extracted release folder requires an exact file inventory and SHA-256 manifest match. The installer and final hidden cleanup helper both reject extra or modified files, nested directories, reparse points, repository folders and protected system locations. Removal of user settings and logs is a separate explicit choice.

## Known 1.5.4 maintenance note

The 1.5.4 update helper has a rollback edge case in the post-startup backup-cleanup sequence: if deleting the launcher backup fails after the application backup has already been deleted, the cleanup exception can enter rollback without both original backups being available. The new version has already passed its health check at that point, so this is a reliability/rollback consistency defect rather than a failure of the signature check. The helper shipped in 1.5.5 separates cleanup from rollback. Clients upgrading from 1.5.4 still use the old helper for that transition.

The local configuration loader also treats broad read failures as a recoverable configuration-file problem. A transient filesystem or permissions error can therefore be confused with malformed JSON. This should be narrowed so only actual parse/corruption failures trigger backup-and-default recovery.
