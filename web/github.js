// Small client for the GitHub REST API. The website keeps no server of its own:
// every read and every save is a call to api.github.com with the visitor's token.
(function () {
  const API = 'https://api.github.com';
  const cfg = window.LB_CONFIG;

  class GitHubError extends Error {
    constructor(status, message) { super(message); this.status = status; }
  }

  function utf8ToBase64(text) {
    const bytes = new TextEncoder().encode(text);
    return bytesToBase64(bytes);
  }
  function bytesToBase64(bytes) {
    let bin = '';
    for (let i = 0; i < bytes.length; i += 0x8000) {
      bin += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
    }
    return btoa(bin);
  }

  const GH = {
    token: null,
    repoPath() { return `/repos/${cfg.owner}/${cfg.repo}`; },
    contentsPath(path) {
      return `${this.repoPath()}/contents/${path.split('/').map(encodeURIComponent).join('/')}`;
    },

    async request(path, { method = 'GET', body, accept = 'application/vnd.github+json', as = 'json' } = {}) {
      const headers = { Accept: accept, 'X-GitHub-Api-Version': '2022-11-28' };
      if (this.token) headers.Authorization = `Bearer ${this.token}`;
      if (body !== undefined) headers['Content-Type'] = 'application/json';
      let res;
      try {
        res = await fetch(API + path, {
          method, headers, cache: 'no-store',
          body: body === undefined ? undefined : JSON.stringify(body),
        });
      } catch (e) {
        throw new GitHubError(0, 'Could not reach GitHub. Check your internet connection.');
      }
      if (!res.ok) {
        let msg = res.statusText;
        try { msg = (await res.json()).message || msg; } catch (_) { /* not JSON */ }
        throw new GitHubError(res.status, msg);
      }
      if (as === 'text') return res.text();
      if (as === 'blob') return res.blob();
      if (res.status === 204) return null;
      return res.json();
    },

    // Lists the data folder: name, path and sha of each file.
    listDir(path) {
      return this.request(`${this.contentsPath(path)}?ref=${encodeURIComponent(cfg.branch)}`);
    },
    // Reads a file's text. The raw media type also works for files over 1 MB.
    readText(path) {
      return this.request(`${this.contentsPath(path)}?ref=${encodeURIComponent(cfg.branch)}`,
        { accept: 'application/vnd.github.raw+json', as: 'text' });
    },
    readBlob(path) {
      return this.request(`${this.contentsPath(path)}?ref=${encodeURIComponent(cfg.branch)}`,
        { accept: 'application/vnd.github.raw+json', as: 'blob' });
    },
    async fileSha(path) {
      try {
        const meta = await this.request(`${this.contentsPath(path)}?ref=${encodeURIComponent(cfg.branch)}`);
        return meta.sha;
      } catch (e) {
        if (e.status === 404) return null;
        throw e;
      }
    },
    // Saves a file as one commit. `sha` is the version the change was based on;
    // GitHub refuses the save (409) if someone else changed the file since.
    async writeText(path, text, sha, message) {
      return this.writeBase64(path, utf8ToBase64(text), sha, message);
    },
    async writeBytes(path, bytes, sha, message) {
      return this.writeBase64(path, bytesToBase64(bytes), sha, message);
    },
    async writeBase64(path, content, sha, message) {
      const body = { message, content, branch: cfg.branch };
      if (sha) body.sha = sha;
      const res = await this.request(this.contentsPath(path), { method: 'PUT', body });
      return res.content.sha;
    },
    async deleteFile(path, sha, message) {
      return this.request(this.contentsPath(path), { method: 'DELETE', body: { message, sha, branch: cfg.branch } });
    },
    commits(path, page = 1) {
      return this.request(`${this.repoPath()}/commits?path=${encodeURIComponent(path)}&sha=${encodeURIComponent(cfg.branch)}&per_page=50&page=${page}`);
    },
    commitUrl(sha) { return `https://github.com/${cfg.owner}/${cfg.repo}/commit/${sha}`; },
    fileUrl(path) { return `https://github.com/${cfg.owner}/${cfg.repo}/blob/${cfg.branch}/${path}`; },
  };

  window.GH = GH;
  window.GitHubError = GitHubError;
})();
