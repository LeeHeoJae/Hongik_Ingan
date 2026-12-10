const https = require('https');

// HTTPS agent that can open a connection before the request that needs it.
class PreconnectAgent extends https.Agent {
  #warmSockets = new Map();

  // Opens DNS/TCP/TLS only. No HTTP request or cookie is sent.
  preconnect(host) {
    const prefix = `${host}:443:`;
    const hasSocket = [this.sockets, this.freeSockets].some((pool) =>
      Object.keys(pool).some((name) => name.startsWith(prefix)));
    if (hasSocket || this.#warmSockets.has(host)) return;

    const socket = super.createConnection({
      ...this.options,
      host,
      port: 443,
      servername: host
    });
    const discard = () => {
      if (this.#warmSockets.get(host) === socket) this.#warmSockets.delete(host);
      socket.destroy();
    };
    this.#warmSockets.set(host, socket);
    socket.on('error', discard);
    socket.once('end', discard);
    socket.once('close', discard);
    socket.once('timeout', discard);
    // An unused warm connection must not keep the process alive.
    socket.unref();
  }

  createConnection(options, callback) {
    const socket = this.#warmSockets.get(options.host);
    if (socket && Number(options.port) === 443) {
      this.#warmSockets.delete(options.host);
      if (!socket.destroyed && socket.writable) {
        socket.removeAllListeners('timeout');
        socket.ref();
        return socket;
      }
    }
    return super.createConnection(options, callback);
  }
}

module.exports = { PreconnectAgent };
