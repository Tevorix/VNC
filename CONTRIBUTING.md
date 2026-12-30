# Contributing

Start with the [build instructions](README.md#build-on-your-mac). For a substantial change, describe the user problem in an issue first. Follow the [security policy](SECURITY.md) for vulnerabilities.

1. Create a focused branch and keep credentials, host details, binaries and signing files out of Git.
2. Explain the behavior before and after the change. Include reproducible tests for changes to authentication or session handling.
3. Build the app and test with a device you control. Include macOS, CPU architecture and VNC server versions in the pull request. Distinguish simulated coverage from live tests.
4. For UI changes include a screenshot with fictional data. Check light and dark appearances.
5. Submit only material you have permission to share under the project's license.

For website changes run `node website/test.mjs` with Node 20 or newer. Check mobile layout and both the source-only and published-release states.
