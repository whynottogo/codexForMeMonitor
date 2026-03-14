const CAPTURE_TARGET = {
  matchPrefix: 'https://codex-for.me/web/api/v1/users/summary',
  bridgeURL: 'http://127.0.0.1:43827/capture'
};

const TARGET_URLS = [`${CAPTURE_TARGET.matchPrefix}*`];
const lastCaptureKeys = new Map();

chrome.webRequest.onBeforeSendHeaders.addListener(
  async (details) => {
    const header = (details.requestHeaders || []).find(
      (item) => item && item.name && item.name.toLowerCase() === 'authorization'
    );

    const authorization = header && typeof header.value === 'string' ? header.value.trim() : '';
    if (!authorization || !details.url.startsWith(CAPTURE_TARGET.matchPrefix)) {
      return;
    }

    const captureKey = `${details.url}::${authorization}`;
    if (lastCaptureKeys.get(CAPTURE_TARGET.bridgeURL) === captureKey) {
      return;
    }

    lastCaptureKeys.set(CAPTURE_TARGET.bridgeURL, captureKey);

    try {
      await fetch(CAPTURE_TARGET.bridgeURL, {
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
    urls: TARGET_URLS
  },
  ['requestHeaders', 'extraHeaders']
);
