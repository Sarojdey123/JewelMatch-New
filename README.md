# JewelMatch New — updated source

Includes Flutter Android source, outfit photo picker, four-tab navigation, locally persisted wishlist and shopping bag, editable profile name, Netlify AI proxy function, and GitHub Actions APK workflow.

## Required setup before AI can work
1. Deploy this folder to a Netlify site. The Netlify site must contain `netlify/functions/analyze-outfit.js`.
2. In Netlify environment variables set `MODAL_PROXY_TOKEN_ID` and `MODAL_PROXY_TOKEN_SECRET`. Optionally set `MODAL_ENDPOINT` and `MODAL_MODEL`.
3. In GitHub repository Settings → Secrets and variables → Actions → Variables, add `API_URL` with the full deployed function URL, e.g. `https://YOUR-SITE.netlify.app/.netlify/functions/analyze-outfit`.
4. Push the files to the `main` branch. GitHub Actions builds an APK artifact.

## Important limitations
- The Modal endpoint/model must support image input and the OpenAI-compatible chat-completions image format. Verify this with the Modal deployment before expecting live image analysis.
- The function expects the model to return JSON with exactly 10 objects under `recommendations`.
- Wishlist and bag are stored locally on the device. Product catalogue, checkout/payment, cloud account/login, and real product images/prices are not implemented.
- This source ZIP has not been built or tested on a Flutter toolchain in this environment. GitHub Actions is configured to perform the Android build; inspect its result before installing.
