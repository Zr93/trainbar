# Release checklist

## Version and validation

1. Update `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`.
2. Update the Python SDK version when its public API changes.
3. Run `./scripts/check.sh`.
4. Run the privacy audit: `./scripts/audit_public_release.sh`.
5. Build the DMG with `./scripts/package_dmg.sh`.
6. Verify the printed SHA-256 and test the mounted app on a clean macOS account.

## Signing

Local builds are ad-hoc signed. Before distributing a binary broadly:

1. Sign with a Developer ID Application certificate.
2. Submit the DMG to Apple's notarization service.
3. Staple and validate the notarization ticket.
4. Publish the checksum with the GitHub Release.

Never commit signing certificates, API keys, profiles, keychains, or notarization credentials.
