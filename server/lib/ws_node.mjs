// The smallest WebSocket server that does the job, for the Node copy of the server (local runs,
// tests and the CI autoplay bot). Text frames, ping/pong, close, fragments. No dependencies: the
// Cloudflare copy uses the platform's own WebSocketPair instead (worker.mjs).
import { createHash } from "node:crypto";

const GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";

export class NodeSocket {
  constructor(sock, maxBytes) {
    this.sock = sock;
    this.max = maxBytes;
    this.buf = Buffer.alloc(0);
    this.parts = [];
    this.open = true;
    this.onmessage = () => {};
    this.onclose = () => {};
    sock.on("data", (d) => this._data(d));
    sock.on("close", () => this._gone());
    sock.on("error", () => this._gone());
  }

  send(text) {
    if (!this.open) return;
    this._frame(0x1, Buffer.from(text, "utf8"));
  }

  close(code = 1000, why = "") {
    if (!this.open) return;
    const r = Buffer.from(String(why).slice(0, 100), "utf8");
    const p = Buffer.alloc(2 + r.length);
    p.writeUInt16BE(code, 0);
    r.copy(p, 2);
    this._frame(0x8, p);
    this.sock.end();
    this._gone();
  }

  _gone() {
    if (!this.open) return;
    this.open = false;
    this.onclose();
  }

  _frame(op, payload) {
    const n = payload.length;
    let head;
    if (n < 126) head = Buffer.from([0x80 | op, n]);
    else if (n < 65536) {
      head = Buffer.alloc(4);
      head[0] = 0x80 | op; head[1] = 126; head.writeUInt16BE(n, 2);
    } else {
      head = Buffer.alloc(10);
      head[0] = 0x80 | op; head[1] = 127; head.writeBigUInt64BE(BigInt(n), 2);
    }
    try { this.sock.write(Buffer.concat([head, payload])); } catch { this._gone(); }
  }

  _data(d) {
    this.buf = Buffer.concat([this.buf, d]);
    for (;;) {
      if (this.buf.length < 2) return;
      const b0 = this.buf[0], b1 = this.buf[1];
      const fin = (b0 & 0x80) !== 0, op = b0 & 0x0f, masked = (b1 & 0x80) !== 0;
      let len = b1 & 0x7f, off = 2;
      if (len === 126) {
        if (this.buf.length < 4) return;
        len = this.buf.readUInt16BE(2); off = 4;
      } else if (len === 127) {
        if (this.buf.length < 10) return;
        const big = this.buf.readBigUInt64BE(2);
        if (big > BigInt(this.max)) return this.close(1009, "too big");
        len = Number(big); off = 10;
      }
      if (len > this.max) return this.close(1009, "too big");
      const need = off + (masked ? 4 : 0) + len;
      if (this.buf.length < need) return;
      let payload = this.buf.subarray(off + (masked ? 4 : 0), need);
      if (masked) {
        const mask = this.buf.subarray(off, off + 4);
        payload = Buffer.from(payload);
        for (let i = 0; i < payload.length; i++) payload[i] ^= mask[i & 3];
      }
      this.buf = this.buf.subarray(need);
      if (op === 0x8) return this.close(1000, "");
      if (op === 0x9) { this._frame(0xa, payload); continue; }
      if (op === 0xa) continue;
      if (op === 0x1 || op === 0x0) {
        this.parts.push(payload);
        const total = this.parts.reduce((a, p) => a + p.length, 0);
        if (total > this.max) return this.close(1009, "too big");
        if (fin) {
          const text = Buffer.concat(this.parts).toString("utf8");
          this.parts = [];
          this.onmessage(text);
        }
      }
      // binary frames are ignored
    }
  }
}

/** Finish the HTTP upgrade. Returns a NodeSocket, or null after refusing. */
export function acceptUpgrade(req, socket, maxBytes = 1 << 20) {
  const key = req.headers["sec-websocket-key"];
  if (String(req.headers.upgrade ?? "").toLowerCase() !== "websocket" || !key) {
    socket.end("HTTP/1.1 400 Bad Request\r\n\r\n");
    return null;
  }
  const accept = createHash("sha1").update(key + GUID).digest("base64");
  socket.write("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n" +
    `Sec-WebSocket-Accept: ${accept}\r\n\r\n`);
  socket.setNoDelay(true);
  return new NodeSocket(socket, maxBytes);
}
