const fs = require('fs/promises');
const http = require('http');
const path = require('path');

const proxyHandler = require('../api/proxy');
const mealVoteHandler = require('./meal_vote_handler').createHandler();
const mealChoiceHandler = require('./meal_choice_handler').createHandler();
const seatHistoryHandler = require('./seat_history_handler').createHandler();
const splashHandler = require('./splash_handler').createHandler();
const mealVoteRoutes = new Set(['vote-cleanup']);

const rootDir = path.resolve(__dirname, '..');
const webDir = path.join(rootDir, 'build', 'web');
const indexFile = path.join(webDir, 'index.html');
const port = Number(process.env.PORT || 8080);

const contentTypes = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.wasm': 'application/wasm',
  '.woff2': 'font/woff2'
};

const server = http.createServer((req, res) => {
  const pathname = req.url.split('?')[0];
  if (pathname === '/api/seat-history') {
    seatHistoryHandler(req, res);
    return;
  }
  if (pathname === '/api/splash') {
    splashHandler(req, res);
    return;
  }
  if (pathname === '/api/meal-choice') {
    mealChoiceHandler(req, res);
    return;
  }
  const voteRoute = pathname.replace(/^\/api\//, '');
  if (pathname.startsWith('/api/') && mealVoteRoutes.has(voteRoute)) {
    mealVoteHandler(voteRoute, req, res);
    return;
  }
  if (req.url.startsWith('/api/proxy')) {
    proxyHandler(req, res);
    return;
  }

  serveStatic(req, res);
});

server.listen(port, () => {
  console.log(`Hongik Ingan web server: http://localhost:${port}`);
});

async function serveStatic(req, res) {
  res.setHeader('Cross-Origin-Opener-Policy', 'same-origin');
  res.setHeader('Cross-Origin-Embedder-Policy', 'credentialless');

  let filePath;
  try {
    filePath = staticRequestPath(req.url);
  } catch (_) {
    res.statusCode = 400;
    res.end('Invalid request path.');
    return;
  }

  if (filePath === null) {
    res.statusCode = 403;
    res.end('Forbidden');
    return;
  }

  try {
    const stats = await fs.stat(filePath).catch((error) => {
      if (isMissingFile(error)) return null;
      throw error;
    });
    if (!stats) {
      if (isStaticAsset(req.url)) return notFound(res);
      filePath = indexFile;
    } else if (stats.isDirectory()) {
      filePath = path.join(filePath, 'index.html');
    }

    let data;
    try {
      data = await fs.readFile(filePath);
    } catch (error) {
      if (!isMissingFile(error) || filePath === indexFile) throw error;
      if (isStaticAsset(req.url)) return notFound(res);
      filePath = indexFile;
      data = await fs.readFile(filePath);
    }
    const extension = path.extname(filePath).toLowerCase();
    res.setHeader('Content-Type', contentTypes[extension] || 'application/octet-stream');
    if (
      extension === '.html' ||
      extension === '.js' ||
      extension === '.mjs' ||
      extension === '.json'
    ) {
      res.setHeader('Cache-Control', 'no-store');
    }
    if (/\.[a-f0-9]{8}(?:\.[^/]+)?$/.test(filePath) &&
        (filePath.startsWith(path.join(webDir, 'assets') + path.sep) || /^main\.dart\./.test(path.basename(filePath)))) {
      res.setHeader('Cache-Control', 'public, max-age=31536000, immutable');
    }
    res.end(data);
  } catch (_) {
    res.statusCode = 500;
    res.end('Failed to read static file.');
  }
}

function staticRequestPath(url) {
  const requestUrl = new URL(url, `http://localhost:${port}`);
  const decodedPath = decodeURIComponent(requestUrl.pathname);
  if (decodedPath.includes('\0')) throw new Error('Invalid request path.');
  const filePath = path.resolve(webDir, `.${decodedPath}`);
  const relativePath = path.relative(webDir, filePath);
  if (
    relativePath === '..' ||
    relativePath.startsWith(`..${path.sep}`) ||
    path.isAbsolute(relativePath)
  ) {
    return null;
  }
  return filePath;
}

function isMissingFile(error) {
  return error.code === 'ENOENT' || error.code === 'ENOTDIR';
}

function isStaticAsset(url) {
  const pathname = decodeURIComponent(new URL(url, 'http://localhost').pathname);
  return /^\/(?:assets|canvaskit|icons|fonts|api)(?:\/|$)/.test(pathname) || /\/[^/]*\.[^/]+$/.test(pathname);
}

function notFound(res) {
  res.statusCode = 404;
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('Content-Type', 'text/plain; charset=utf-8');
  res.end('Not found');
}
