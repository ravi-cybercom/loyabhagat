// Loya Bhagat website. Reads and saves the records kept as JSON files in the
// GitHub repository (see config.js), using the visitor's own GitHub token.
// Every save is a commit, so the repository history is the activity log.
(function () {
  'use strict';

  const cfg = window.LB_CONFIG;
  const FILES = ['settings', 'branches', 'sants', 'devotees', 'families', 'relationships'];
  const TOKEN_KEY = 'lb.github.token';
  const $main = document.getElementById('main');

  // ---------------------------------------------------------------------------
  // State
  const db = {};      // name -> data
  const shas = {};    // name -> sha of the version we loaded or last saved
  const photoUrls = new Map(); // devotee id -> object URL
  let mapInstance = null;

  // ---------------------------------------------------------------------------
  // Helpers
  const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const attr = esc;
  const today = () => new Date().toISOString().slice(0, 10);
  const byId = (list, id) => list.find((x) => x.id === id);
  const titleCase = (s) => String(s || '').replace(/_/g, ' ').replace(/^\w/, (c) => c.toUpperCase());

  function fullName(d) {
    if (!d) return 'Unknown';
    return [d.first_name, d.middle_name, d.surname].filter(Boolean).join(' ') || d.code;
  }
  function age(d) {
    if (!d.date_of_birth) return '';
    const b = new Date(d.date_of_birth);
    if (isNaN(b)) return '';
    const end = d.life_status === 'deceased' && d.date_of_death ? new Date(d.date_of_death) : new Date();
    let a = end.getFullYear() - b.getFullYear();
    const m = end.getMonth() - b.getMonth();
    if (m < 0 || (m === 0 && end.getDate() < b.getDate())) a--;
    return a;
  }
  function yearsAssociated(d) {
    if (!d.joined_on) return '';
    const y = new Date().getFullYear() - new Date(d.joined_on).getFullYear();
    return isNaN(y) ? '' : y;
  }
  function currentAddress(d) {
    const cur = (d.addresses || []).filter((a) => !a.valid_to);
    return cur.find((a) => a.type === 'current_residential') || cur.find((a) => a.type === 'permanent') || cur[0] || null;
  }
  function primaryPhone(d) {
    const c = (d.contacts || []).filter((x) => x.type !== 'email');
    return (c.find((x) => x.is_primary) || c[0] || {}).value || '';
  }
  function branchName(id) { const b = byId(db.branches, id); return b ? b.name : ''; }
  function relLabel(code) {
    const t = db.settings.relationship_types.find((x) => x.code === code);
    return t ? t.label : titleCase(code);
  }
  function initials(d) { return ((d.first_name || '?')[0] + (d.surname || '')[0]).toUpperCase(); }
  function nextCode(list, prefix, digits) {
    const max = list.reduce((m, x) => Math.max(m, parseInt(String(x.code || '').replace(/\D/g, ''), 10) || 0), 0);
    return prefix + String(max + 1).padStart(digits, '0');
  }
  function newId(prefix) { return prefix + Date.now().toString(36) + Math.random().toString(36).slice(2, 6); }

  function toast(msg, bad) {
    const t = document.getElementById('toast');
    t.textContent = msg;
    t.className = 'toast' + (bad ? ' bad' : '');
    t.hidden = false;
    clearTimeout(toast.timer);
    toast.timer = setTimeout(() => { t.hidden = true; }, bad ? 7000 : 3500);
  }

  function parseHash() {
    const raw = location.hash.replace(/^#\/?/, '');
    const [path, query] = raw.split('?');
    return { parts: path.split('/').filter(Boolean), params: new URLSearchParams(query || '') };
  }
  function go(hash) { location.hash = hash; }

  function explain(e) {
    if (!(e instanceof GitHubError)) return e.message || String(e);
    if (e.status === 401) return 'GitHub did not accept the token. It may have expired. Sign out and sign in with a new one.';
    if (e.status === 403) return 'Your token is not allowed to do this. To save changes it needs Contents: Read and write on this repository.';
    if (e.status === 404) return `The token cannot see ${cfg.owner}/${cfg.repo} or its ${cfg.dataPath} folder on the ${cfg.branch} branch.`;
    if (e.status === 409 || e.status === 422) return 'Someone else saved a change to the same records a moment ago. Reload the page and make your change again.';
    return e.message;
  }

  // ---------------------------------------------------------------------------
  // Loading and saving
  async function loadAll() {
    const listing = await GH.listDir(cfg.dataPath);
    const byName = Object.fromEntries(listing.map((f) => [f.name, f]));
    await Promise.all(FILES.map(async (name) => {
      const f = byName[name + '.json'];
      if (!f) {
        db[name] = name === 'settings' ? {} : [];
        shas[name] = null;
        return;
      }
      db[name] = JSON.parse(await GH.readText(f.path));
      shas[name] = f.sha;
    }));
    db.settings = Object.assign({
      sansthan_name: '', categories: [], seva_types: [], languages: [], relationship_types: [],
    }, db.settings);
  }

  async function save(name, message) {
    const text = JSON.stringify(db[name], null, 1) + '\n';
    shas[name] = await GH.writeText(`${cfg.dataPath}/${name}.json`, text, shas[name], message);
  }

  // Runs a change and saves the files it touched. On failure the page reloads
  // the data so what is shown matches what is stored.
  async function commit(names, message, change, button) {
    if (button) button.disabled = true;
    const before = names.map((n) => JSON.stringify(db[n]));
    try {
      change();
      for (const n of names) await save(n, message);
      toast('Saved to GitHub');
      return true;
    } catch (e) {
      names.forEach((n, i) => { db[n] = JSON.parse(before[i]); });
      toast(explain(e), true);
      return false;
    } finally {
      if (button) button.disabled = false;
    }
  }

  async function photoUrl(d) {
    if (!d.photo) return null;
    if (photoUrls.has(d.id)) return photoUrls.get(d.id);
    try {
      const blob = await GH.readBlob(d.photo);
      const url = URL.createObjectURL(blob);
      photoUrls.set(d.id, url);
      return url;
    } catch (_) {
      return null;
    }
  }

  function resizeImage(file, max) {
    return new Promise((resolve, reject) => {
      const img = new Image();
      img.onload = () => {
        const scale = Math.min(1, max / Math.max(img.width, img.height));
        const c = document.createElement('canvas');
        c.width = Math.round(img.width * scale);
        c.height = Math.round(img.height * scale);
        c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
        URL.revokeObjectURL(img.src);
        c.toBlob((b) => (b ? resolve(b) : reject(new Error('Could not read the picture.'))), 'image/jpeg', 0.85);
      };
      img.onerror = () => reject(new Error('Could not read the picture.'));
      img.src = URL.createObjectURL(file);
    });
  }

  // ---------------------------------------------------------------------------
  // Sign in
  function renderSignIn(error) {
    document.getElementById('top').hidden = true;
    const tokenUrl = 'https://github.com/settings/personal-access-tokens/new';
    $main.innerHTML = `
      <div class="signin card">
        <h1>Loya Bhagat</h1>
        <p class="muted">Devotee records, kept in the private GitHub repository <strong>${esc(cfg.owner)}/${esc(cfg.repo)}</strong>. Sign in with a GitHub token that can open that repository.</p>
        <h3>Get a token once</h3>
        <ol class="small">
          <li>Open <a href="${tokenUrl}" target="_blank" rel="noopener">GitHub › Fine-grained tokens › Generate new token</a>.</li>
          <li>Under <em>Repository access</em> choose <em>Only select repositories</em> and pick <strong>${esc(cfg.repo)}</strong>.</li>
          <li>Under <em>Permissions</em>, set <em>Contents</em> to <strong>Read-only</strong> to view, or <strong>Read and write</strong> to also add and edit records.</li>
          <li>Generate it and paste it below. People without access to the repository cannot see anything here.</li>
        </ol>
        <form id="signin-form" class="form">
          <label class="wide">GitHub token
            <input id="token" type="password" autocomplete="off" required placeholder="github_pat_…">
          </label>
          <div class="checks wide"><label><input type="checkbox" id="remember"> Remember me on this device</label></div>
          ${error ? `<p class="error wide">${esc(error)}</p>` : ''}
          <div class="wide"><button class="primary" type="submit">Sign in</button></div>
        </form>
      </div>`;
    document.getElementById('signin-form').addEventListener('submit', async (ev) => {
      ev.preventDefault();
      const token = document.getElementById('token').value.trim();
      const remember = document.getElementById('remember').checked;
      ev.submitter && (ev.submitter.disabled = true);
      await start(token, remember);
    });
  }

  async function start(token, remember) {
    GH.token = token;
    $main.innerHTML = '<p class="muted">Loading records from GitHub…</p>';
    try {
      await loadAll();
    } catch (e) {
      sessionStorage.removeItem(TOKEN_KEY);
      localStorage.removeItem(TOKEN_KEY);
      GH.token = null;
      renderSignIn(explain(e));
      return;
    }
    if (remember === true) localStorage.setItem(TOKEN_KEY, token);
    sessionStorage.setItem(TOKEN_KEY, token);
    document.getElementById('top').hidden = false;
    route();
  }

  document.getElementById('signout').addEventListener('click', () => {
    sessionStorage.removeItem(TOKEN_KEY);
    localStorage.removeItem(TOKEN_KEY);
    GH.token = null;
    photoUrls.forEach((u) => URL.revokeObjectURL(u));
    photoUrls.clear();
    history.replaceState(null, '', location.pathname + location.search);
    renderSignIn();
  });

  // ---------------------------------------------------------------------------
  // Router
  function route() {
    if (!GH.token) return renderSignIn();
    if (mapInstance) { mapInstance.remove(); mapInstance = null; }
    const { parts, params } = parseHash();
    const page = parts[0] || 'dashboard';
    document.querySelectorAll('[data-nav]').forEach((a) => {
      const map = { devotee: 'devotees', family: 'families' };
      a.classList.toggle('on', a.dataset.nav === (map[page] || page));
    });
    window.scrollTo(0, 0);
    try {
      switch (page) {
        case 'dashboard': return renderDashboard();
        case 'devotees': return renderDevotees(params);
        case 'devotee':
          if (parts[1] === 'new') return renderDevoteeForm(null);
          if (parts[2] === 'edit') return renderDevoteeForm(byId(db.devotees, parts[1]));
          return renderDevotee(byId(db.devotees, parts[1]));
        case 'families': return renderFamilies(params);
        case 'family':
          if (parts[1] === 'new') return renderFamilyForm(null);
          if (parts[2] === 'edit') return renderFamilyForm(byId(db.families, parts[1]));
          return renderFamily(byId(db.families, parts[1]));
        case 'branches': return renderBranches(parts[1]);
        case 'sants': return renderSants(parts[1]);
        case 'map': return renderMap(params);
        case 'history': return renderHistory();
        default: return renderDashboard();
      }
    } catch (e) {
      console.error(e);
      $main.innerHTML = `<p class="error">${esc(e.message)}</p>`;
    }
  }
  window.addEventListener('hashchange', route);

  function notFound(what) {
    $main.innerHTML = `<div class="card"><h2>${esc(what)} not found</h2><p class="muted">It may have been removed. <a href="#/dashboard">Back to the dashboard</a></p></div>`;
  }

  // ---------------------------------------------------------------------------
  // Dashboard
  function countBy(list, fn) {
    const m = new Map();
    list.forEach((x) => { const k = fn(x); if (k !== '' && k != null) m.set(k, (m.get(k) || 0) + 1); });
    return [...m.entries()].sort((a, b) => b[1] - a[1]);
  }
  function bars(entries, link, label = (k) => k) {
    const max = Math.max(1, ...entries.map((e) => e[1]));
    if (!entries.length) return '<p class="muted small">No records yet.</p>';
    return `<div class="bars">${entries.map(([k, v]) => `
      <a class="bar" href="${attr(link(k))}"><span class="l">${esc(label(k))}</span>
        <span class="track"><span class="fill" style="width:${(v / max) * 100}%"></span></span><span class="v">${v}</span></a>`).join('')}</div>`;
  }
  function ageGroup(d) {
    const a = age(d);
    if (a === '') return 'Unknown';
    if (a < 18) return 'Under 18';
    if (a < 30) return '18 to 29';
    if (a < 45) return '30 to 44';
    if (a < 60) return '45 to 59';
    return '60 and over';
  }

  function renderDashboard() {
    const active = db.devotees.filter((d) => d.record_status !== 'archived');
    const alive = active.filter((d) => d.life_status !== 'deceased');
    const tile = (n, l, href) => `<a class="tile" href="${attr(href)}"><div class="n">${n}</div><div class="l">${esc(l)}</div></a>`;
    const ageOrder = ['Under 18', '18 to 29', '30 to 44', '45 to 59', '60 and over', 'Unknown'];
    const ages = countBy(alive, ageGroup).sort((a, b) => ageOrder.indexOf(a[0]) - ageOrder.indexOf(b[0]));
    $main.innerHTML = `
      <div class="head"><div><h1>${esc(db.settings.sansthan_name || 'Dashboard')}</h1>
        <p class="muted">Every number opens the devotees behind it.</p></div></div>
      ${db.settings.note ? `<p class="notice">${esc(db.settings.note)}</p>` : ''}
      <div class="tiles">
        ${tile(alive.length, 'Devotees', '#/devotees')}
        ${tile(db.families.length, 'Families', '#/families')}
        ${tile(db.branches.filter((b) => b.is_active !== false).length, 'Branches', '#/branches')}
        ${tile(db.sants.filter((s) => s.is_active !== false).length, 'Sants', '#/sants')}
        ${tile(alive.filter((d) => d.association_status === 'under_review').length, 'Under review', '#/devotees?assoc=under_review')}
        ${tile(active.filter((d) => d.life_status === 'deceased').length, 'Deceased', '#/devotees?life=deceased')}
      </div>
      <div class="grid">
        <div class="card"><h2>By branch</h2>${bars(countBy(alive, (d) => d.branch_id), (k) => `#/devotees?branch=${k}`, branchName)}</div>
        <div class="card"><h2>By gender</h2>${bars(countBy(alive, (d) => d.gender), (k) => `#/devotees?gender=${k}`, titleCase)}</div>
        <div class="card"><h2>By age</h2>${bars(ages, (k) => `#/devotees?age=${encodeURIComponent(k)}`)}</div>
        <div class="card"><h2>By category</h2>${bars(countBy(alive, (d) => d.category), (k) => `#/devotees?category=${encodeURIComponent(k)}`)}</div>
        <div class="card"><h2>Association</h2>${bars(countBy(alive, (d) => d.association_status), (k) => `#/devotees?assoc=${k}`, titleCase)}</div>
        <div class="card"><h2>By city</h2>${bars(countBy(alive, (d) => (currentAddress(d) || {}).city).slice(0, 8), (k) => `#/devotees?q=${encodeURIComponent(k)}`)}</div>
        <div class="card"><h2>Seva</h2>${bars(countBy(alive.flatMap((d) => (d.seva || []).map((s) => ({ s: s.type }))), (x) => x.s), (k) => `#/devotees?seva=${encodeURIComponent(k)}`)}</div>
      </div>`;
  }

  // ---------------------------------------------------------------------------
  // Devotees list
  function devoteeMatches(d, f) {
    if (f.status === 'archived' ? d.record_status !== 'archived' : d.record_status === 'archived') return false;
    if (f.branch && d.branch_id !== f.branch) return false;
    if (f.gender && d.gender !== f.gender) return false;
    if (f.life && (d.life_status || 'alive') !== f.life) return false;
    if (!f.life && f.status !== 'archived' && d.life_status === 'deceased' && !f.q) { /* show deceased only when asked */ return false; }
    if (f.category && d.category !== f.category) return false;
    if (f.assoc && d.association_status !== f.assoc) return false;
    if (f.age && ageGroup(d) !== f.age) return false;
    if (f.seva && !(d.seva || []).some((s) => s.type === f.seva)) return false;
    if (f.q) {
      const q = f.q.toLowerCase();
      const fam = db.families.filter((x) => x.members.some((m) => m.devotee_id === d.id)).map((x) => x.name + ' ' + x.code);
      const hay = [fullName(d), d.code, d.father_name, d.occupation, ...fam,
        ...(d.contacts || []).map((c) => c.value + ' ' + c.value.replace(/\D/g, '')),
        ...(d.addresses || []).map((a) => [a.area, a.city, a.district, a.state, a.country, a.postal_code, a.full_address].join(' '))]
        .join(' ').toLowerCase();
      if (!q.split(/\s+/).every((w) => hay.includes(w))) return false;
    }
    return true;
  }

  function options(list, selected, blank) {
    return (blank != null ? `<option value="">${esc(blank)}</option>` : '') +
      list.map((o) => {
        const [v, l] = Array.isArray(o) ? o : [o, o];
        return `<option value="${attr(v)}"${String(v) === String(selected ?? '') ? ' selected' : ''}>${esc(l)}</option>`;
      }).join('');
  }

  function renderDevotees(params) {
    const f = Object.fromEntries(['q', 'branch', 'gender', 'life', 'category', 'assoc', 'age', 'seva', 'status'].map((k) => [k, params.get(k) || '']));
    const list = db.devotees.filter((d) => devoteeMatches(d, f)).sort((a, b) => fullName(a).localeCompare(fullName(b)));
    const shown = list.slice(0, 500);
    const sel = (key, label, opts) => `<select data-f="${key}" aria-label="${attr(label)}">${options(opts, f[key], label)}</select>`;
    $main.innerHTML = `
      <div class="head"><div><h1>Devotees</h1><p class="muted">${list.length} found</p></div>
        <div class="actions"><button id="export" type="button">Download CSV</button>
        <a class="btn primary" href="#/devotee/new">Add devotee</a></div></div>
      <div class="filters">
        <input type="search" data-f="q" value="${attr(f.q)}" placeholder="Search name, code, phone, family or place" aria-label="Search">
        ${sel('branch', 'All branches', db.branches.map((b) => [b.id, b.name]))}
        ${sel('gender', 'Any gender', [['male', 'Male'], ['female', 'Female']])}
        ${sel('life', 'Living', [['alive', 'Living'], ['deceased', 'Deceased']])}
        ${sel('category', 'Any category', db.settings.categories)}
        ${sel('assoc', 'Any association', [['active', 'Active'], ['inactive', 'Inactive'], ['temporarily_away', 'Temporarily away'], ['under_review', 'Under review']])}
        ${sel('seva', 'Any seva', db.settings.seva_types)}
        ${sel('status', 'Current records', [['archived', 'Archived records']])}
        ${f.age ? `<span class="pill accent">Age ${esc(f.age)}</span>` : ''}
        ${Object.values(f).some(Boolean) ? '<a href="#/devotees">Clear</a>' : ''}
      </div>
      <div class="table-wrap"><table>
        <thead><tr><th>Code</th><th>Name</th><th>Branch</th><th>Place</th><th>Phone</th><th>Age</th><th>Status</th></tr></thead>
        <tbody>${shown.map((d) => {
          const a = currentAddress(d) || {};
          return `<tr class="click" data-href="#/devotee/${attr(d.id)}">
            <td class="code">${esc(d.code)}</td>
            <td><a href="#/devotee/${attr(d.id)}">${esc(fullName(d))}</a></td>
            <td>${esc(branchName(d.branch_id))}</td>
            <td>${esc([a.area, a.city].filter(Boolean).join(', '))}</td>
            <td>${esc(primaryPhone(d))}</td>
            <td>${esc(age(d))}</td>
            <td>${statusPills(d)}</td></tr>`;
        }).join('') || '<tr><td colspan="7" class="muted">No devotees match.</td></tr>'}</tbody>
      </table></div>
      ${list.length > shown.length ? `<p class="muted small">Showing the first ${shown.length}. Narrow the search to see the rest.</p>` : ''}`;

    const apply = () => {
      const p = new URLSearchParams();
      $main.querySelectorAll('[data-f]').forEach((el) => { if (el.value) p.set(el.dataset.f, el.value); });
      if (f.age) p.set('age', f.age);
      const h = '#/devotees' + (p.toString() ? '?' + p : '');
      history.replaceState(null, '', h);
      const focused = document.activeElement && document.activeElement.dataset.f;
      const pos = document.activeElement && document.activeElement.selectionStart;
      renderDevotees(p);
      if (focused) {
        const el = $main.querySelector(`[data-f="${focused}"]`);
        el.focus();
        if (pos != null && el.setSelectionRange) el.setSelectionRange(pos, pos);
      }
    };
    let timer;
    $main.querySelectorAll('[data-f]').forEach((el) => {
      el.addEventListener(el.tagName === 'INPUT' ? 'input' : 'change', () => { clearTimeout(timer); timer = setTimeout(apply, 200); });
    });
    $main.querySelectorAll('tr[data-href]').forEach((tr) => tr.addEventListener('click', (e) => {
      if (e.target.tagName !== 'A') go(tr.dataset.href);
    }));
    document.getElementById('export').addEventListener('click', () => downloadCsv(list));
  }

  function statusPills(d) {
    const p = [];
    if (d.record_status === 'archived') p.push('<span class="pill">Archived</span>');
    if (d.life_status === 'deceased') p.push('<span class="pill bad">Deceased</span>');
    const a = d.association_status;
    if (a === 'active') p.push('<span class="pill ok">Active</span>');
    else if (a) p.push(`<span class="pill warn">${esc(titleCase(a))}</span>`);
    return p.join(' ');
  }

  function downloadCsv(list) {
    const cols = [
      ['Code', (d) => d.code], ['First name', (d) => d.first_name], ['Middle name', (d) => d.middle_name], ['Surname', (d) => d.surname],
      ['Gender', (d) => d.gender], ['Date of birth', (d) => d.date_of_birth], ['Age', age], ['Branch', (d) => branchName(d.branch_id)],
      ['Phone', primaryPhone], ['Email', (d) => ((d.contacts || []).find((c) => c.type === 'email') || {}).value],
      ['Address', (d) => (currentAddress(d) || {}).full_address], ['Area', (d) => (currentAddress(d) || {}).area],
      ['City', (d) => (currentAddress(d) || {}).city], ['State', (d) => (currentAddress(d) || {}).state],
      ['Country', (d) => (currentAddress(d) || {}).country], ['Postal code', (d) => (currentAddress(d) || {}).postal_code],
      ['Occupation', (d) => d.occupation], ['Education', (d) => d.education], ['Blood group', (d) => d.blood_group],
      ['Category', (d) => d.category], ['Association', (d) => d.association_status], ['Life status', (d) => d.life_status],
      ['Seva', (d) => (d.seva || []).map((s) => s.type).join('; ')],
    ];
    const cell = (v) => { const s = String(v ?? ''); return /[",\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s; };
    const csv = [cols.map((c) => c[0]).join(','), ...list.map((d) => cols.map((c) => cell(c[1](d))).join(','))].join('\r\n');
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob(['\ufeff' + csv], { type: 'text/csv' }));
    a.download = `devotees-${today()}.csv`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }

  // ---------------------------------------------------------------------------
  // Devotee detail
  function renderDevotee(d) {
    if (!d) return notFound('Devotee');
    const fams = db.families.filter((f) => f.members.some((m) => m.devotee_id === d.id));
    // Show each relationship from this devotee's view: "<other> is my <type>".
    const mine = db.relationships.filter((r) => r.to === d.id);
    const addresses = (d.addresses || []).slice().sort((a, b) => (a.valid_to ? 1 : 0) - (b.valid_to ? 1 : 0) || String(b.valid_from).localeCompare(String(a.valid_from)));
    const fact = (label, value) => (value === '' || value == null ? '' : `<dt>${esc(label)}</dt><dd>${value}</dd>`);
    const sants = (d.sant_ids || []).map((id) => byId(db.sants, id)).filter(Boolean);
    const joinedThrough = d.joined_through_id ? byId(db.devotees, d.joined_through_id) : null;

    $main.innerHTML = `
      <div class="head">
        <div class="profile"><div class="photo" id="photo">${esc(initials(d))}</div>
          <div><h1>${esc(fullName(d))}</h1>
          <p class="muted">${esc(d.code)} · ${esc(branchName(d.branch_id))} ${statusPills(d)}</p></div></div>
        <div class="actions">
          <a class="btn primary" href="#/devotee/${attr(d.id)}/edit">Edit</a>
          <label class="btn">Photo<input type="file" accept="image/*" id="photo-input" hidden></label>
          <button type="button" id="archive">${d.record_status === 'archived' ? 'Restore' : 'Archive'}</button>
        </div>
      </div>
      <div class="grid">
        <div class="card"><h2>Personal</h2><dl class="facts">
          ${fact('Father', esc(d.father_name))}
          ${fact('Gender', esc(titleCase(d.gender)))}
          ${fact('Date of birth', d.date_of_birth ? esc(d.date_of_birth) + (d.dob_is_approximate ? ' (approximate)' : '') : '')}
          ${fact('Age', esc(age(d)))}
          ${fact('Blood group', esc(d.blood_group))}
          ${fact('Education', esc(d.education))}
          ${fact('Occupation', esc(d.occupation))}
          ${fact('Languages', esc((d.languages || []).join(', ')))}
          ${fact('Vehicles', esc(Object.entries(d.vehicles || {}).filter(([, n]) => n > 0).map(([k, n]) => `${n} ${k}`).join(', ')))}
          ${fact('Life status', d.life_status === 'deceased' ? `Deceased${d.date_of_death ? ' on ' + esc(d.date_of_death) : ''}` : 'Living')}
        </dl></div>
        <div class="card"><h2>Contact</h2>
          ${(d.contacts || []).length ? `<ul class="list">${d.contacts.map((c) => `<li><span>${c.type === 'email' ? `<a href="mailto:${attr(c.value)}">${esc(c.value)}</a>` : `<a href="tel:${attr(c.value.replace(/[^\d+]/g, ''))}">${esc(c.value)}</a>`}</span>
            <span>${c.is_primary ? '<span class="pill accent">Primary</span>' : ''} ${c.is_whatsapp ? '<span class="pill">WhatsApp</span>' : ''} <span class="pill">${esc(titleCase(c.type))}</span></span></li>`).join('')}</ul>` : '<p class="muted">No contact details.</p>'}
        </div>
        <div class="card"><h2>Association</h2><dl class="facts">
          ${fact('Branch', esc(branchName(d.branch_id)))}
          ${fact('Status', esc(titleCase(d.association_status)))}
          ${fact('Category', esc(d.category))}
          ${fact('Joined', d.joined_on ? `${esc(d.joined_on)} (${yearsAssociated(d)} years)` : '')}
          ${fact('Joined through', joinedThrough ? `<a href="#/devotee/${attr(joinedThrough.id)}">${esc(fullName(joinedThrough))}</a>` : esc(d.joined_through))}
          ${fact('Sants', sants.map((s) => esc(s.name)).join(', '))}
          ${fact('Seva', (d.seva || []).map((s) => `${esc(s.type)}${s.level ? ` <span class="muted small">(${esc(titleCase(s.level))})</span>` : ''}`).join('<br>'))}
        </dl></div>
      </div>
      <div class="card"><h2>Addresses</h2>
        ${addresses.length ? `<div class="table-wrap" style="border:0"><table><thead><tr><th>Type</th><th>Address</th><th>From</th><th>To</th><th>Map</th></tr></thead><tbody>
          ${addresses.map((a) => `<tr><td>${esc(titleCase(a.type))}${a.valid_to ? '' : ' <span class="pill ok">Current</span>'}${a.ownership ? `<div class="muted small">${esc(titleCase(a.ownership))}</div>` : ''}</td>
            <td>${esc([a.full_address, a.landmark, a.area, a.city, a.district !== a.city ? a.district : '', a.state, a.country, a.postal_code].filter(Boolean).join(', '))}
              ${a.reason || a.stay_reason ? `<div class="muted small">${esc([a.reason, a.stay_reason && titleCase(a.stay_reason)].filter(Boolean).join(' · '))}</div>` : ''}</td>
            <td class="code">${esc(a.valid_from)}</td><td class="code">${esc(a.valid_to)}</td>
            <td>${a.lat != null && a.lat !== '' ? `<a target="_blank" rel="noopener" href="https://www.openstreetmap.org/?mlat=${attr(a.lat)}&mlon=${attr(a.lng)}#map=17/${attr(a.lat)}/${attr(a.lng)}">Open</a>` : ''}</td></tr>`).join('')}
        </tbody></table></div>` : '<p class="muted">No addresses.</p>'}
      </div>
      <div class="grid">
        <div class="card"><h2>Family</h2>
          ${fams.length ? `<ul class="list">${fams.map((f) => {
            const m = f.members.find((x) => x.devotee_id === d.id);
            return `<li><a href="#/family/${attr(f.id)}">${esc(f.name)}</a><span>${m.is_primary ? '<span class="pill accent">Main</span>' : ''} <span class="pill">${esc(titleCase(m.membership))}</span></span></li>`;
          }).join('')}</ul>` : '<p class="muted">Not in a family yet.</p>'}
          <h3>Relatives</h3>
          ${mine.length ? `<ul class="list">${mine.map((r) => {
            const o = byId(db.devotees, r.from);
            return `<li><span><a href="#/devotee/${attr(r.from)}">${esc(fullName(o))}</a> <span class="muted small">${esc(relLabel(r.type))}</span></span>
              <button class="link danger" type="button" data-unrel="${attr(r.from)}">Remove</button></li>`;
          }).join('')}</ul>` : '<p class="muted small">No relatives linked.</p>'}
          <form id="rel-form" class="stack">
            <input list="devotee-names" id="rel-person" placeholder="Relative's name or code" required aria-label="Relative">
            <select id="rel-type" aria-label="Is my">${options(db.settings.relationship_types.map((t) => [t.code, t.label]), '', 'is my…')}</select>
            <button type="submit">Add relative</button>
          </form>
          ${devoteeDatalist(d.id)}
        </div>
        <div class="card"><h2>Notes</h2>
          ${d.notes ? `<p style="white-space:pre-wrap">${esc(d.notes)}</p>` : '<p class="muted small">No notes.</p>'}
          <h3>Admin notes</h3>
          ${d.admin_notes ? `<p style="white-space:pre-wrap">${esc(d.admin_notes)}</p>` : '<p class="muted small">No admin notes.</p>'}
          <p class="muted small">Added ${esc(d.created_at)} · Changed ${esc(d.updated_at)} · <a href="#/history">History</a></p>
        </div>
      </div>`;

    photoUrl(d).then((url) => {
      const el = document.getElementById('photo');
      if (url && el) el.outerHTML = `<img class="photo" id="photo" src="${attr(url)}" alt="">`;
    });

    document.getElementById('photo-input').addEventListener('change', async (ev) => {
      const file = ev.target.files[0];
      if (!file) return;
      try {
        toast('Uploading photo…');
        const blob = await resizeImage(file, 800);
        const bytes = new Uint8Array(await blob.arrayBuffer());
        const path = `${cfg.dataPath}/photos/${d.id}.jpg`;
        const sha = await GH.fileSha(path);
        await GH.writeBytes(path, bytes, sha, `Photo for ${d.code} ${fullName(d)}`);
        if (photoUrls.has(d.id)) URL.revokeObjectURL(photoUrls.get(d.id));
        photoUrls.set(d.id, URL.createObjectURL(blob));
        if (d.photo !== path) {
          await commit(['devotees'], `Photo for ${d.code} ${fullName(d)}`, () => { d.photo = path; d.updated_at = today(); });
        } else toast('Photo saved');
        renderDevotee(d);
      } catch (e) {
        toast(explain(e), true);
      }
    });

    document.getElementById('archive').addEventListener('click', async (ev) => {
      const archiving = d.record_status !== 'archived';
      if (archiving && !confirm(`Archive ${fullName(d)}? The record is kept and can be restored.`)) return;
      const ok = await commit(['devotees'], `${archiving ? 'Archive' : 'Restore'} ${d.code} ${fullName(d)}`, () => {
        d.record_status = archiving ? 'archived' : 'active';
        d.updated_at = today();
      }, ev.currentTarget);
      if (ok) renderDevotee(d);
    });

    document.getElementById('rel-form').addEventListener('submit', async (ev) => {
      ev.preventDefault();
      const other = findDevoteeByLabel(document.getElementById('rel-person').value);
      const type = document.getElementById('rel-type').value;
      if (!other) return toast('Pick a relative from the list.', true);
      if (!type) return toast('Choose how they are related.', true);
      if (other.id === d.id) return toast('A devotee cannot be their own relative.', true);
      const t = db.settings.relationship_types.find((x) => x.code === type);
      const inverse = d.gender === 'female' ? t.inverse_female : t.inverse_male;
      const ok = await commit(['relationships'], `Link ${other.code} as ${t.label} of ${d.code}`, () => {
        db.relationships = db.relationships.filter((r) => !((r.from === other.id && r.to === d.id) || (r.from === d.id && r.to === other.id)));
        db.relationships.push({ from: other.id, type, to: d.id });
        if (inverse) db.relationships.push({ from: d.id, type: inverse, to: other.id });
      }, ev.submitter);
      if (ok) renderDevotee(d);
    });

    $main.querySelectorAll('[data-unrel]').forEach((b) => b.addEventListener('click', async () => {
      const other = byId(db.devotees, b.dataset.unrel);
      if (!confirm(`Remove the link between ${fullName(d)} and ${fullName(other)}?`)) return;
      const ok = await commit(['relationships'], `Remove link between ${d.code} and ${other ? other.code : b.dataset.unrel}`, () => {
        db.relationships = db.relationships.filter((r) => !((r.from === b.dataset.unrel && r.to === d.id) || (r.from === d.id && r.to === b.dataset.unrel)));
      }, b);
      if (ok) renderDevotee(d);
    }));
  }

  function devoteeLabel(d) { return `${fullName(d)} · ${d.code}`; }
  function devoteeDatalist(excludeId) {
    return `<datalist id="devotee-names">${db.devotees.filter((x) => x.id !== excludeId && x.record_status !== 'archived')
      .map((x) => `<option value="${attr(devoteeLabel(x))}"></option>`).join('')}</datalist>`;
  }
  function findDevoteeByLabel(label) {
    const v = String(label || '').trim();
    if (!v) return null;
    return db.devotees.find((x) => devoteeLabel(x) === v) ||
      db.devotees.find((x) => x.code.toLowerCase() === v.toLowerCase()) ||
      db.devotees.find((x) => fullName(x).toLowerCase() === v.toLowerCase()) || null;
  }

  // ---------------------------------------------------------------------------
  // Devotee form
  const ADDRESS_TYPES = [['permanent', 'Permanent'], ['current_residential', 'Current residence'], ['temporary', 'Temporary'], ['business', 'Business']];
  const OWNERSHIP = [['owned', 'Owned'], ['rented', 'Rented'], ['family_owned', 'Family owned'], ['other', 'Other'], ['unknown', 'Unknown']];
  const STAY = [['employment', 'Employment'], ['education', 'Education'], ['business', 'Business'], ['marriage', 'Marriage'], ['medical', 'Medical'], ['other', 'Other']];

  function contactRow(c = {}) {
    return `<div class="row form" data-row="contact">
      <label>Type<select name="type">${options(db.settings.contact_types && db.settings.contact_types.length ? db.settings.contact_types.map((t) => [t, titleCase(t)]) : [['mobile', 'Mobile'], ['landline', 'Landline'], ['email', 'Email']], c.type || 'mobile')}</select></label>
      <label>Number or email<input name="value" value="${attr(c.value)}"></label>
      <div class="checks"><label><input type="checkbox" name="is_primary"${c.is_primary ? ' checked' : ''}> Primary</label>
        <label><input type="checkbox" name="is_whatsapp"${c.is_whatsapp ? ' checked' : ''}> WhatsApp</label>
        <button type="button" class="link danger" data-remove>Remove</button></div>
    </div>`;
  }
  function addressRow(a = {}) {
    const f = (name, label, cls = '') => `<label class="${cls}">${label}<input name="${name}" value="${attr(a[name])}"></label>`;
    return `<fieldset class="row" data-row="address"><legend>Address</legend><div class="form">
      <label>Type<select name="type">${options(ADDRESS_TYPES, a.type || 'permanent')}</select></label>
      <label>Ownership<select name="ownership">${options(OWNERSHIP, a.ownership, '—')}</select></label>
      ${f('full_address', 'House, building, street', 'wide')}
      ${f('landmark', 'Landmark')}${f('area', 'Area')}${f('city', 'City')}${f('district', 'District')}
      ${f('state', 'State')}${f('country', 'Country')}${f('postal_code', 'Postal code')}
      ${f('lat', 'Latitude')}${f('lng', 'Longitude')}
      <label>From<input type="date" name="valid_from" value="${attr(a.valid_from)}"></label>
      <label>Until (empty if current)<input type="date" name="valid_to" value="${attr(a.valid_to)}"></label>
      <label>Living away because<select name="stay_reason">${options(STAY, a.stay_reason, '—')}</select></label>
      ${f('reason', 'Reason for change')}
      <div class="wide"><button type="button" class="link danger" data-remove>Remove this address</button></div>
    </div></fieldset>`;
  }

  function renderDevoteeForm(d) {
    const isNew = !d;
    if (!isNew && !d.id) return notFound('Devotee');
    const v = d || {
      gender: 'male', life_status: 'alive', record_status: 'active', association_status: 'under_review',
      contacts: [{ type: 'mobile', value: '', is_primary: true, is_whatsapp: true }], addresses: [{ type: 'permanent', valid_from: today() }],
      languages: [], vehicles: {}, seva: [], sant_ids: [],
    };
    const t = (name, label, type = 'text', cls = '') => `<label class="${cls}">${label}<input type="${type}" name="${name}" value="${attr(v[name])}"></label>`;
    const sevaLevel = (s) => (v.seva || []).find((x) => x.type === s);
    $main.innerHTML = `
      <div class="head"><div><h1>${isNew ? 'Add devotee' : 'Edit ' + esc(fullName(d))}</h1>
        <p class="muted">${isNew ? 'A new code is given when you save.' : esc(d.code)}</p></div></div>
      <form id="devotee-form">
        <div class="card"><h2>Personal</h2><div class="form">
          ${t('first_name', 'First name')}${t('middle_name', 'Middle name')}${t('surname', 'Surname')}${t('father_name', 'Father’s name')}
          <label>Gender<select name="gender">${options([['male', 'Male'], ['female', 'Female']], v.gender)}</select></label>
          ${t('date_of_birth', 'Date of birth', 'date')}
          <div class="checks"><label><input type="checkbox" name="dob_is_approximate"${v.dob_is_approximate ? ' checked' : ''}> Date of birth is approximate</label></div>
          <label>Blood group<select name="blood_group">${options(['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'unknown'], v.blood_group, '—')}</select></label>
          ${t('education', 'Education')}${t('occupation', 'Occupation')}
          <label>Cars<input type="number" min="0" name="vehicles.car" value="${attr((v.vehicles || {}).car || 0)}"></label>
          <label>Bikes<input type="number" min="0" name="vehicles.bike" value="${attr((v.vehicles || {}).bike || 0)}"></label>
          <div class="field wide">Languages<div class="checks">${db.settings.languages.map((l) => `<label><input type="checkbox" name="languages" value="${attr(l)}"${(v.languages || []).includes(l) ? ' checked' : ''}> ${esc(l)}</label>`).join('')}</div></div>
          <label>Life status<select name="life_status">${options([['alive', 'Living'], ['deceased', 'Deceased']], v.life_status)}</select></label>
          ${t('date_of_death', 'Date of death', 'date')}
        </div></div>
        <div class="card"><h2>Contact</h2><div class="rows" id="contacts">${(v.contacts || []).map(contactRow).join('')}</div>
          <button type="button" id="add-contact">Add contact</button></div>
        <div class="card"><h2>Addresses</h2><p class="muted small">When someone moves, set an end date on the old address and add the new one, so the history is kept.</p>
          <div class="rows" id="addresses">${(v.addresses || []).map(addressRow).join('')}</div>
          <button type="button" id="add-address">Add address</button></div>
        <div class="card"><h2>Association</h2><div class="form">
          <label>Branch<select name="branch_id">${options(db.branches.map((b) => [b.id, b.name]), v.branch_id, '—')}</select></label>
          <label>Association status<select name="association_status">${options([['active', 'Active'], ['inactive', 'Inactive'], ['temporarily_away', 'Temporarily away'], ['under_review', 'Under review']], v.association_status)}</select></label>
          <label>Category<select name="category">${options(db.settings.categories, v.category, '—')}</select></label>
          ${t('joined_on', 'Joined on', 'date')}
          <label>Joined through<input name="joined_through_label" list="devotee-names" value="${attr(v.joined_through_id ? devoteeLabel(byId(db.devotees, v.joined_through_id) || {}) : v.joined_through)}"></label>
          <div class="field wide">Sants<div class="checks">${db.sants.map((s) => `<label><input type="checkbox" name="sant_ids" value="${attr(s.id)}"${(v.sant_ids || []).includes(s.id) ? ' checked' : ''}> ${esc(s.name)}</label>`).join('') || '<span class="muted">No Sants yet.</span>'}</div></div>
          <div class="field wide">Seva<div class="form">${db.settings.seva_types.map((s) => `<label>${esc(s)}<select name="seva:${attr(s)}">${options([['can_help', 'Can help'], ['experienced', 'Experienced']], (sevaLevel(s) || {}).level || (sevaLevel(s) ? 'can_help' : ''), 'No')}</select></label>`).join('')}</div></div>
        </div></div>
        <div class="card"><h2>Notes</h2><div class="form">
          <label class="wide">Notes<textarea name="notes">${esc(v.notes)}</textarea></label>
          <label class="wide">Admin notes<textarea name="admin_notes">${esc(v.admin_notes)}</textarea></label>
        </div></div>
        ${devoteeDatalist(v.id)}
        <div class="actions"><button class="primary" type="submit">${isNew ? 'Add devotee' : 'Save changes'}</button>
          <a class="btn" href="${isNew ? '#/devotees' : '#/devotee/' + attr(d.id)}">Cancel</a></div>
      </form>`;

    const wireRemove = (root) => root.querySelectorAll('[data-remove]').forEach((b) => { b.onclick = () => b.closest('.row').remove(); });
    wireRemove($main);
    document.getElementById('add-contact').onclick = () => {
      document.getElementById('contacts').insertAdjacentHTML('beforeend', contactRow({ type: 'mobile' }));
      wireRemove($main);
    };
    document.getElementById('add-address').onclick = () => {
      document.getElementById('addresses').insertAdjacentHTML('beforeend', addressRow({ type: 'current_residential', valid_from: today() }));
      wireRemove($main);
    };

    document.getElementById('devotee-form').addEventListener('submit', async (ev) => {
      ev.preventDefault();
      const form = ev.currentTarget;
      const fd = new FormData(form);
      const val = (k) => String(fd.get(k) ?? '').trim();
      if (!val('first_name') && !val('surname')) return toast('Enter at least a first name or surname.', true);

      const rows = (kind) => [...form.querySelectorAll(`[data-row="${kind}"]`)].map((row) => {
        const o = {};
        row.querySelectorAll('[name]').forEach((el) => { o[el.name] = el.type === 'checkbox' ? el.checked : el.value.trim(); });
        return o;
      });
      const contacts = rows('contact').filter((c) => c.value);
      if (contacts.length && !contacts.some((c) => c.is_primary)) contacts[0].is_primary = true;
      const addresses = rows('address').filter((a) => a.full_address || a.area || a.city).map((a) => ({
        ...a, lat: a.lat === '' ? null : Number(a.lat), lng: a.lng === '' ? null : Number(a.lng),
      }));
      if (addresses.some((a) => (a.lat !== null && isNaN(a.lat)) || (a.lng !== null && isNaN(a.lng)))) return toast('Latitude and longitude must be numbers.', true);
      for (const type of ['permanent', 'current_residential']) {
        if (addresses.filter((a) => a.type === type && !a.valid_to).length > 1) {
          return toast(`Only one current ${type === 'permanent' ? 'permanent address' : 'residence'} is allowed. Give the older one an end date.`, true);
        }
      }
      const jt = findDevoteeByLabel(val('joined_through_label'));
      const phoneDigits = contacts.filter((c) => c.type !== 'email').map((c) => c.value.replace(/\D/g, '').slice(-10)).filter((x) => x.length >= 6);
      const dup = db.devotees.find((x) => x.id !== v.id && (x.contacts || []).some((c) => phoneDigits.includes(c.value.replace(/\D/g, '').slice(-10))));
      if (isNew && dup && !confirm(`${fullName(dup)} (${dup.code}) has the same phone number. Add this devotee anyway?`)) return;

      const updated = {
        first_name: val('first_name'), middle_name: val('middle_name'), surname: val('surname'), father_name: val('father_name'),
        gender: val('gender'), date_of_birth: val('date_of_birth'), dob_is_approximate: fd.get('dob_is_approximate') === 'on',
        blood_group: val('blood_group'), education: val('education'), occupation: val('occupation'),
        vehicles: { car: Number(val('vehicles.car')) || 0, bike: Number(val('vehicles.bike')) || 0 },
        languages: fd.getAll('languages'), life_status: val('life_status'),
        date_of_death: val('life_status') === 'deceased' ? val('date_of_death') : '',
        contacts, addresses, branch_id: val('branch_id'), association_status: val('association_status'), category: val('category'),
        joined_on: val('joined_on'), joined_through_id: jt ? jt.id : '', joined_through: jt ? '' : val('joined_through_label'),
        sant_ids: fd.getAll('sant_ids'),
        seva: db.settings.seva_types.filter((s) => val('seva:' + s)).map((s) => ({ type: s, level: val('seva:' + s) })),
        notes: val('notes'), admin_notes: val('admin_notes'), updated_at: today(),
      };
      let target = d;
      const ok = await commit(['devotees'], isNew ? `Add devotee ${updated.first_name} ${updated.surname}` : `Update ${d.code} ${fullName(d)}`, () => {
        if (isNew) {
          target = { id: newId('d'), code: nextCode(db.devotees, 'LB-', 6), record_status: 'active', photo: '', created_at: today(), ...updated };
          db.devotees.push(target);
        } else {
          Object.assign(d, updated);
        }
      }, ev.submitter);
      if (ok) go('#/devotee/' + target.id);
    });
  }

  // ---------------------------------------------------------------------------
  // Families
  function renderFamilies(params) {
    const q = (params.get('q') || '').toLowerCase();
    const list = db.families.filter((f) => !q || (f.name + ' ' + f.code + ' ' + branchName(f.branch_id) + ' ' +
      f.members.map((m) => fullName(byId(db.devotees, m.devotee_id))).join(' ')).toLowerCase().includes(q));
    $main.innerHTML = `
      <div class="head"><div><h1>Families</h1><p class="muted">${list.length} families</p></div>
        <div class="actions"><a class="btn primary" href="#/family/new">Add family</a></div></div>
      <div class="filters"><input type="search" id="fq" value="${attr(params.get('q') || '')}" placeholder="Search family, member or branch" aria-label="Search families"></div>
      <div class="table-wrap"><table><thead><tr><th>Code</th><th>Family</th><th>Head</th><th>Branch</th><th>Members</th></tr></thead><tbody>
        ${list.map((f) => `<tr class="click" data-href="#/family/${attr(f.id)}"><td class="code">${esc(f.code)}</td>
          <td><a href="#/family/${attr(f.id)}">${esc(f.name)}</a></td><td>${esc(f.head_id ? fullName(byId(db.devotees, f.head_id)) : '')}</td>
          <td>${esc(branchName(f.branch_id))}</td><td>${f.members.length}</td></tr>`).join('') || '<tr><td colspan="5" class="muted">No families match.</td></tr>'}
      </tbody></table></div>`;
    const fq = document.getElementById('fq');
    let timer;
    fq.addEventListener('input', () => {
      clearTimeout(timer);
      timer = setTimeout(() => {
        const pos = fq.selectionStart;
        history.replaceState(null, '', '#/families' + (fq.value ? '?q=' + encodeURIComponent(fq.value) : ''));
        renderFamilies(new URLSearchParams(fq.value ? 'q=' + encodeURIComponent(fq.value) : ''));
        const el = document.getElementById('fq'); el.focus(); el.setSelectionRange(pos, pos);
      }, 200);
    });
    $main.querySelectorAll('tr[data-href]').forEach((tr) => tr.addEventListener('click', (e) => { if (e.target.tagName !== 'A') go(tr.dataset.href); }));
  }

  function renderFamily(f) {
    if (!f) return notFound('Family');
    const head = f.head_id ? byId(db.devotees, f.head_id) : null;
    const relToHead = (id) => {
      if (!head) return '';
      if (id === head.id) return 'Head';
      const r = db.relationships.find((x) => x.from === id && x.to === head.id);
      return r ? relLabel(r.type) : '';
    };
    $main.innerHTML = `
      <div class="head"><div><h1>${esc(f.name)}</h1><p class="muted">${esc([f.code, branchName(f.branch_id)].filter(Boolean).join(' · '))}</p></div>
        <div class="actions"><a class="btn primary" href="#/family/${attr(f.id)}/edit">Edit</a></div></div>
      <div class="table-wrap"><table><thead><tr><th>Code</th><th>Name</th><th>Relation to head</th><th>Joined family by</th><th>Age</th><th>Status</th></tr></thead><tbody>
        ${f.members.map((m) => {
          const d = byId(db.devotees, m.devotee_id);
          if (!d) return '';
          return `<tr class="click" data-href="#/devotee/${attr(d.id)}"><td class="code">${esc(d.code)}</td>
            <td><a href="#/devotee/${attr(d.id)}">${esc(fullName(d))}</a></td><td>${esc(relToHead(d.id))}</td>
            <td>${esc(titleCase(m.membership))}${m.is_primary ? '' : ' <span class="pill">Not main family</span>'}</td>
            <td>${esc(age(d))}</td><td>${statusPills(d)}</td></tr>`;
        }).join('') || '<tr><td colspan="6" class="muted">No members yet.</td></tr>'}
      </tbody></table></div>
      ${f.notes ? `<div class="card" style="margin-top:1rem"><h2>Notes</h2><p style="white-space:pre-wrap">${esc(f.notes)}</p></div>` : ''}`;
    $main.querySelectorAll('tr[data-href]').forEach((tr) => tr.addEventListener('click', (e) => { if (e.target.tagName !== 'A') go(tr.dataset.href); }));
  }

  function memberRow(m = {}) {
    const d = m.devotee_id ? byId(db.devotees, m.devotee_id) : null;
    return `<div class="row form" data-row="member">
      <label>Devotee<input name="person" list="devotee-names" value="${attr(d ? devoteeLabel(d) : '')}"></label>
      <label>Joined family by<select name="membership">${options([['birth', 'Birth'], ['marriage', 'Marriage'], ['adoption', 'Adoption'], ['other', 'Other']], m.membership || 'birth')}</select></label>
      <div class="checks"><label><input type="checkbox" name="is_primary"${m.is_primary !== false ? ' checked' : ''}> Main family</label>
        <button type="button" class="link danger" data-remove>Remove</button></div></div>`;
  }

  function renderFamilyForm(f) {
    const isNew = !f;
    const v = f || { members: [{}] };
    $main.innerHTML = `
      <div class="head"><h1>${isNew ? 'Add family' : 'Edit ' + esc(f.name)}</h1></div>
      <form id="family-form">
        <div class="card"><div class="form">
          <label>Family name<input name="name" value="${attr(v.name)}" required placeholder="Patel family, Maninagar"></label>
          <label>Branch<select name="branch_id">${options(db.branches.map((b) => [b.id, b.name]), v.branch_id, '—')}</select></label>
          <label>Head of family<input name="head" list="devotee-names" value="${attr(v.head_id ? devoteeLabel(byId(db.devotees, v.head_id) || {}) : '')}"></label>
          <label class="wide">Notes<textarea name="notes">${esc(v.notes)}</textarea></label>
        </div></div>
        <div class="card"><h2>Members</h2><div class="rows" id="members">${v.members.map(memberRow).join('')}</div>
          <button type="button" id="add-member">Add member</button></div>
        ${devoteeDatalist(null)}
        <div class="actions"><button class="primary" type="submit">${isNew ? 'Add family' : 'Save changes'}</button>
          <a class="btn" href="${isNew ? '#/families' : '#/family/' + attr(f.id)}">Cancel</a></div>
      </form>`;
    const wireRemove = () => $main.querySelectorAll('[data-remove]').forEach((b) => { b.onclick = () => b.closest('.row').remove(); });
    wireRemove();
    document.getElementById('add-member').onclick = () => { document.getElementById('members').insertAdjacentHTML('beforeend', memberRow({})); wireRemove(); };
    document.getElementById('family-form').addEventListener('submit', async (ev) => {
      ev.preventDefault();
      const form = ev.currentTarget;
      const fd = new FormData(form);
      const members = [];
      for (const row of form.querySelectorAll('[data-row="member"]')) {
        const label = row.querySelector('[name=person]').value.trim();
        if (!label) continue;
        const d = findDevoteeByLabel(label);
        if (!d) return toast(`“${label}” is not a devotee. Pick a name from the list.`, true);
        if (members.some((m) => m.devotee_id === d.id)) continue;
        members.push({ devotee_id: d.id, membership: row.querySelector('[name=membership]').value, is_primary: row.querySelector('[name=is_primary]').checked });
      }
      const headLabel = String(fd.get('head') || '').trim();
      const head = headLabel ? findDevoteeByLabel(headLabel) : null;
      if (headLabel && !head) return toast('Pick the head of family from the list.', true);
      if (head && !members.some((m) => m.devotee_id === head.id)) members.unshift({ devotee_id: head.id, membership: 'birth', is_primary: true });
      const data = { name: String(fd.get('name')).trim(), branch_id: String(fd.get('branch_id')), head_id: head ? head.id : '', notes: String(fd.get('notes') || '').trim(), members };
      let target = f;
      const ok = await commit(['families'], isNew ? `Add family ${data.name}` : `Update family ${f.code} ${data.name}`, () => {
        if (isNew) { target = { id: newId('f'), code: nextCode(db.families, 'FAM-', 5), ...data }; db.families.push(target); } else Object.assign(f, data);
      }, ev.submitter);
      if (ok) go('#/family/' + target.id);
    });
  }

  // ---------------------------------------------------------------------------
  // Branches and Sants (small lists with an inline form)
  function renderBranches(editId) {
    const counts = countBy(db.devotees.filter((d) => d.record_status !== 'archived' && d.life_status !== 'deceased'), (d) => d.branch_id);
    const count = (id) => (counts.find((c) => c[0] === id) || [0, 0])[1];
    const editing = editId === 'new' ? {} : editId ? byId(db.branches, editId) : null;
    $main.innerHTML = `
      <div class="head"><div><h1>Branches</h1></div><div class="actions"><a class="btn primary" href="#/branches/new">Add branch</a></div></div>
      ${editing ? `<form id="branch-form" class="card"><h2>${editing.id ? 'Edit branch' : 'Add branch'}</h2><div class="form">
        <label>Name<input name="name" required value="${attr(editing.name)}"></label>
        <label>Code<input name="code" required value="${attr(editing.code)}"></label>
        <label>City<input name="city" value="${attr(editing.city)}"></label>
        <label>State<input name="state" value="${attr(editing.state)}"></label>
        <label>Country<input name="country" value="${attr(editing.country)}"></label>
        <div class="checks"><label><input type="checkbox" name="is_active"${editing.is_active !== false ? ' checked' : ''}> Active</label></div>
        <div class="wide actions"><button class="primary" type="submit">Save</button><a class="btn" href="#/branches">Cancel</a></div></div></form>` : ''}
      <div class="table-wrap"><table><thead><tr><th>Code</th><th>Branch</th><th>Place</th><th>Devotees</th><th>Families</th><th></th></tr></thead><tbody>
        ${db.branches.map((b) => `<tr><td class="code">${esc(b.code)}</td><td><a href="#/devotees?branch=${attr(b.id)}">${esc(b.name)}</a> ${b.is_active === false ? '<span class="pill">Inactive</span>' : ''}</td>
          <td>${esc([b.city, b.state, b.country].filter(Boolean).join(', '))}</td><td>${count(b.id)}</td>
          <td>${db.families.filter((f) => f.branch_id === b.id).length}</td><td><a href="#/branches/${attr(b.id)}">Edit</a></td></tr>`).join('')}
      </tbody></table></div>`;
    const form = document.getElementById('branch-form');
    if (form) form.addEventListener('submit', async (ev) => {
      ev.preventDefault();
      const fd = new FormData(form);
      const data = { name: fd.get('name').trim(), code: fd.get('code').trim().toUpperCase(), city: fd.get('city').trim(), state: fd.get('state').trim(), country: fd.get('country').trim(), is_active: fd.get('is_active') === 'on' };
      if (db.branches.some((b) => b.code === data.code && b.id !== editing.id)) return toast('Another branch already has that code.', true);
      const ok = await commit(['branches'], `${editing.id ? 'Update' : 'Add'} branch ${data.name}`, () => {
        if (editing.id) Object.assign(editing, data); else db.branches.push({ id: newId('b'), ...data });
      }, ev.submitter);
      if (ok) go('#/branches');
    });
  }

  function renderSants(editId) {
    const editing = editId === 'new' ? {} : editId ? byId(db.sants, editId) : null;
    $main.innerHTML = `
      <div class="head"><div><h1>Sants</h1></div><div class="actions"><a class="btn primary" href="#/sants/new">Add Sant</a></div></div>
      ${editing ? `<form id="sant-form" class="card"><h2>${editing.id ? 'Edit Sant' : 'Add Sant'}</h2><div class="form">
        <label>Name<input name="name" required value="${attr(editing.name)}"></label>
        <label>Title<input name="title" value="${attr(editing.title)}"></label>
        <div class="field wide">Branches<div class="checks">${db.branches.map((b) => `<label><input type="checkbox" name="branch_ids" value="${attr(b.id)}"${(editing.branch_ids || []).includes(b.id) ? ' checked' : ''}> ${esc(b.name)}</label>`).join('')}</div></div>
        <label class="wide">Notes<textarea name="notes">${esc(editing.notes)}</textarea></label>
        <div class="checks"><label><input type="checkbox" name="is_active"${editing.is_active !== false ? ' checked' : ''}> Active</label></div>
        <div class="wide actions"><button class="primary" type="submit">Save</button><a class="btn" href="#/sants">Cancel</a></div></div></form>` : ''}
      <div class="table-wrap"><table><thead><tr><th>Name</th><th>Title</th><th>Branches</th><th>Devotees</th><th></th></tr></thead><tbody>
        ${db.sants.map((s) => `<tr><td>${esc(s.name)} ${s.is_active === false ? '<span class="pill">Inactive</span>' : ''}</td><td>${esc(s.title)}</td>
          <td>${esc((s.branch_ids || []).map(branchName).join(', '))}</td>
          <td>${db.devotees.filter((d) => (d.sant_ids || []).includes(s.id) && d.record_status !== 'archived').length}</td>
          <td><a href="#/sants/${attr(s.id)}">Edit</a></td></tr>`).join('') || '<tr><td colspan="5" class="muted">No Sants yet.</td></tr>'}
      </tbody></table></div>`;
    const form = document.getElementById('sant-form');
    if (form) form.addEventListener('submit', async (ev) => {
      ev.preventDefault();
      const fd = new FormData(form);
      const data = { name: fd.get('name').trim(), title: fd.get('title').trim(), branch_ids: fd.getAll('branch_ids'), notes: fd.get('notes').trim(), is_active: fd.get('is_active') === 'on' };
      const ok = await commit(['sants'], `${editing.id ? 'Update' : 'Add'} Sant ${data.name}`, () => {
        if (editing.id) Object.assign(editing, data); else db.sants.push({ id: newId('s'), ...data });
      }, ev.submitter);
      if (ok) go('#/sants');
    });
  }

  // ---------------------------------------------------------------------------
  // Map
  function renderMap(params) {
    const branch = params.get('branch') || '';
    $main.innerHTML = `
      <div class="head"><div><h1>Map</h1><p class="muted" id="map-count"></p></div>
        <div class="filters"><select id="map-branch" aria-label="Branch">${options(db.branches.map((b) => [b.id, b.name]), branch, 'All branches')}</select></div></div>
      <div id="map"></div>
      <p class="muted small">Map © OpenStreetMap contributors. Shows each living devotee at their current address.</p>`;
    document.getElementById('map-branch').addEventListener('change', (e) => go('#/map' + (e.target.value ? '?branch=' + e.target.value : '')));
    if (!window.L) { document.getElementById('map').innerHTML = '<p class="error">The map could not load.</p>'; return; }
    const pts = db.devotees.filter((d) => d.record_status !== 'archived' && d.life_status !== 'deceased' && (!branch || d.branch_id === branch))
      .map((d) => ({ d, a: currentAddress(d) })).filter(({ a }) => a && a.lat != null && a.lat !== '' && !isNaN(a.lat));
    document.getElementById('map-count').textContent = `${pts.length} devotees with a map location`;
    mapInstance = L.map('map');
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', { maxZoom: 19, attribution: '© OpenStreetMap contributors' }).addTo(mapInstance);
    const group = L.featureGroup();
    pts.forEach(({ d, a }) => {
      L.circleMarker([a.lat, a.lng], { radius: 7, weight: 2, color: '#fff', fillColor: '#B64E00', fillOpacity: 0.9 })
        .bindPopup(`<strong><a href="#/devotee/${attr(d.id)}">${esc(fullName(d))}</a></strong><br>${esc(d.code)}<br>${esc([a.area, a.city].filter(Boolean).join(', '))}<br>${esc(primaryPhone(d))}<br>
          <a target="_blank" rel="noopener" href="https://www.google.com/maps/dir/?api=1&destination=${attr(a.lat)},${attr(a.lng)}">Navigate</a>`)
        .addTo(group);
    });
    group.addTo(mapInstance);
    if (pts.length) mapInstance.fitBounds(group.getBounds().pad(0.2)); else mapInstance.setView([22.5, 72.5], 5);
  }

  // ---------------------------------------------------------------------------
  // History: the commits that changed the data folder.
  async function renderHistory() {
    $main.innerHTML = `<div class="head"><div><h1>History</h1><p class="muted">Every change saved from this website, and every edit made in GitHub, is a commit in the repository.</p></div></div>
      <div class="table-wrap"><table><thead><tr><th>When</th><th>Who</th><th>Change</th></tr></thead><tbody id="hist"><tr><td colspan="3" class="muted">Loading…</td></tr></tbody></table></div>
      <p class="small"><a target="_blank" rel="noopener" href="${attr(GH.fileUrl(cfg.dataPath))}">Open the data folder on GitHub</a></p>`;
    try {
      const commits = await GH.commits(cfg.dataPath);
      const body = document.getElementById('hist');
      if (!body) return;
      body.innerHTML = commits.map((c) => `<tr><td class="code">${esc(new Date(c.commit.author.date).toLocaleString())}</td>
        <td>${esc(c.author ? c.author.login : c.commit.author.name)}</td>
        <td><a target="_blank" rel="noopener" href="${attr(GH.commitUrl(c.sha))}">${esc(c.commit.message.split('\n')[0])}</a></td></tr>`).join('') ||
        '<tr><td colspan="3" class="muted">No changes yet.</td></tr>';
    } catch (e) {
      const body = document.getElementById('hist');
      if (body) body.innerHTML = `<tr><td colspan="3" class="error">${esc(explain(e))}</td></tr>`;
    }
  }

  // ---------------------------------------------------------------------------
  // Start
  const saved = sessionStorage.getItem(TOKEN_KEY) || localStorage.getItem(TOKEN_KEY);
  if (saved) start(saved, !!localStorage.getItem(TOKEN_KEY)); else renderSignIn();
})();
