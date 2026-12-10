const assert = require('node:assert/strict');
const { EventEmitter } = require('node:events');
const https = require('node:https');
const test = require('node:test');
const { PreconnectAgent } = require('../server/preconnect_agent');
const { preconnectAfterLogin } = require('../server/proxy_upstream');

class FakeSocket extends EventEmitter {
  writable = true;
  destroyed = false;
  ref() {}
  unref() {}
  destroy() { this.destroyed = true; }
}

function setup(t) {
  const opened = [];
  t.mock.method(https.Agent.prototype, 'createConnection', (options) => {
    const socket = new FakeSocket();
    opened.push({ options, socket });
    return socket;
  });
  return { opened, agent: new PreconnectAgent({ keepAlive: true, timeout: 50000 }) };
}

const target = { host: 'at.hongik.ac.kr', port: 443 };

test('a warm connection is opened once and used by one request', (t) => {
  const { opened, agent } = setup(t);
  agent.preconnect(target.host);
  agent.preconnect(target.host);
  assert.equal(opened.length, 1);
  assert.equal(opened[0].options.servername, target.host);
  assert.equal(opened[0].options.timeout, 50000);
  assert.notEqual(agent.createConnection({ ...target, host: 'my.hongik.ac.kr' }), opened[0].socket);
  assert.equal(agent.createConnection(target), opened[0].socket);
  assert.notEqual(agent.createConnection(target), opened[0].socket);
});

test('failed, closed, and idle warm connections are never reused', (t) => {
  for (const event of ['error', 'end', 'close', 'timeout']) {
    const { opened, agent } = setup(t);
    agent.preconnect(target.host);
    opened[0].socket.emit(event, new Error('lost'));
    assert.equal(opened[0].socket.destroyed, true, event);
    assert.notEqual(agent.createConnection(target), opened[0].socket, event);
    t.mock.restoreAll();
  }
});

test('an existing connection makes preconnecting unnecessary', (t) => {
  const { opened, agent } = setup(t);
  agent.freeSockets['at.hongik.ac.kr:443:::::'] = [new FakeSocket()];
  agent.preconnect(target.host);
  assert.equal(opened.length, 0);
});

test('only login requests warm the attendance server', (t) => {
  const hosts = [];
  t.mock.method(PreconnectAgent.prototype, 'preconnect', (host) => hosts.push(host));
  preconnectAfterLogin(new URL('https://apps.hongik.ac.kr/food/food_m.php'));
  preconnectAfterLogin(new URL('https://at.hongik.ac.kr/index.jsp'));
  assert.deepEqual(hosts, []);
  preconnectAfterLogin(new URL('https://ap.hongik.ac.kr/login/LoginExec3.php'));
  assert.deepEqual(hosts, ['at.hongik.ac.kr']);
});
