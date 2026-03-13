const SUMMARY_URL = 'https://codex-for.me/web/api/v1/users/summary';
const BRIDGE_URL = 'http://127.0.0.1:43827/capture';

let lastAuthorization = '';

chrome.webRequest.onBeforeSendHeaders.addListener(
  async (details) => {
    const header = (details.requestHeaders || []).find(
      (item) => item && item.name && item.name.toLowerCase() === 'authorization'
    );

    const authorization = header && typeof header.value === 'string' ? header.value.trim() : '';
    if (!authorization || authorization === lastAuthorization) {
      return;
    }

    lastAuthorization = authorization;

    try {
      await fetch(BRIDGE_URL, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json'
        },
        body: JSON.stringify({
          authorization,
          source: 'chromium-extension',
          requestURL: details.url,
          capturedAt: new Date().toISOString()
        })
      });
    } catch (error) {
      console.error('Failed to forward authorization to Codex Monitor', error);
    }
  },
  {
    urls: [SUMMARY_URL]
  },
  ['requestHeaders', 'extraHeaders']
);
