# vnc.tevorixlabs.com

This folder contains a standalone Cloudflare module Worker. The Worker embeds the Tevorix artwork and uses the brand palette and local font fallbacks. Its device manager is a static illustration with fictional hosts. The site never makes a VNC connection.

## Deploy in the dashboard without npm

1. Open **Workers & Pages** in the Cloudflare dashboard and create a Worker named `tevorix-vnc`. Start with the Hello World template.
2. Choose **Edit code**. Replace the module contents with the entire `worker.js` file, then save and deploy. On macOS use `pbcopy < website/worker.js` from the project root.
3. Open the workers.dev preview. With empty configuration, it shows a preview and no download or GitHub links.
4. Under **Settings → Variables and Secrets**, add the plain-text variables below. Deploy changes. All values are public. Do not add tokens.
5. Under **Settings → Domains & Routes**, add **Custom Domain** and enter `vnc.tevorixlabs.com`. Use the account that manages the active tevorixlabs.com zone. Check any conflicting DNS record before changing it. Cloudflare manages DNS and the certificate for the custom domain.
6. Check the page, source links and artifact downloads privately before announcing. Disable workers.dev if you want only the custom domain.

## Settings

| Variable | Example only | Purpose |
| --- | --- | --- |
| REPOSITORY | tevorixlabs/vnc | Your actual public GitHub owner/repository without a URL or .git suffix |
| RELEASE_TAG | v0.3.0 | Published release tag starting with a digit or v and a digit |
| MAC_ASSET | Tevorix-VNC-macOS.dmg | Exact release asset filename, DMG or ZIP |
| SOURCE_ASSET | Tevorix-VNC-source.tar.gz | Exact uploaded corresponding-source asset filename |
| MAC_LABEL | Apple Silicon · macOS 15+ | Actual verified architecture and minimum OS |

Set only REPOSITORY when the source is public. The page then offers **Build from source**. Leave other variables empty until the [release checklist](../docs/releasing.md) is complete. Use simple filenames with letters, digits, dots, underscores and hyphens. Upload both files to the same release. The Worker validates the shape of these settings, not the existence, signature or safety of remote files. It never calls the GitHub API. Check both links manually. Clear RELEASE_TAG to disable download redirects.

## Optional command line

From this directory run `node test.mjs` for route tests or `npx wrangler dev` for a local server. Use `npx wrangler deploy` only after editing the vars in wrangler.jsonc. Pick a single source of configuration. Deploying from Wrangler with empty values can replace dashboard settings.

[Cloudflare custom domains](https://developers.cloudflare.com/workers/configuration/routing/custom-domains/) · [Variables](https://developers.cloudflare.com/workers/configuration/environment-variables/)
