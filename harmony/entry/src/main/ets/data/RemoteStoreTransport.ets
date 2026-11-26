import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { http } from '@kit.NetworkKit';
import { buffer, url, util } from '@kit.ArkTS';
import { BackupLimits } from './TaskBackup';
import { HttpSettingsStore } from './HttpSettingsStore';
import { SecureSessionStore } from './SecureSessionStore';

export function remoteBytes(text: string): Uint8Array { return new util.TextEncoder().encodeInto(text); }
function hexadecimal(bytes: Uint8Array): string { return buffer.from(bytes).toString('hex'); }
export async function sha256(text: string): Promise<string> {
  // CryptoFramework rejects a zero-length update. S3 signs GET with SHA-256 of the empty payload.
  if (text.length === 0) { return 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'; }
  const digest = cryptoFramework.createMd('SHA256');
  await digest.update({ data: remoteBytes(text) });
  return hexadecimal((await digest.digest()).data);
}

export function remoteEndpoint(raw: string): url.URL {
  const endpoint = url.URL.parseURL(raw.trim());
  if (!endpoint.host || !['http:', 'https:'].includes(endpoint.protocol) || endpoint.username || endpoint.password || endpoint.search || endpoint.hash) {
    throw new Error('请输入完整的服务器地址');
  }
  return endpoint;
}

export async function remoteScope(): Promise<string> {
  const settings = HttpSettingsStore.shared();
  const account = await settings.getAccount();
  return account ? `${await settings.getServerUrl()}|${account.userId}|${account.workspaceId}` : 'local';
}

export async function remoteSecret(provider: string, endpoint: string, user: string): Promise<SecureSessionStore> {
  const scope = await remoteScope();
  return new SecureSessionStore(`qh_${provider}_${await sha256(JSON.stringify([scope, endpoint, user]))}`);
}

export interface RemoteResponse { status: number; body: string; etag: string; }
export async function remoteRequest(address: string, method: http.RequestMethod, headers: Record<string, string>, body?: string): Promise<RemoteResponse> {
  const client = http.createHttp();
  try {
    const response = await client.request(address, { method: method, header: headers, extraData: body,
      expectDataType: http.HttpDataType.STRING, maxRedirects: 0, maxLimit: BackupLimits.maxBytes,
      usingCache: false, connectTimeout: 7000, readTimeout: 15000 });
    const responseHeaders = response.header as Record<string, string>;
    const key = Object.keys(responseHeaders).find((name: string) => name.toLowerCase() === 'etag');
    return { status: response.responseCode, body: String(response.result), etag: key ? responseHeaders[key] : '' };
  } catch (_) { throw new Error('连接失败，请检查地址、网络与证书后重试'); }
  finally { client.destroy(); }
}

export interface S3Config { endpoint: string; bucket: string; key: string; region: string; id: string; secret: string; }
async function hmac(key: Uint8Array, data: string): Promise<Uint8Array> {
  const symmetricKey = await cryptoFramework.createSymKeyGenerator('HMAC').convertKey({ data: key });
  const spec: cryptoFramework.HmacSpec = { algName: 'HMAC', mdName: 'SHA256' };
  const mac = cryptoFramework.createMac(spec);
  await mac.init(symmetricKey);
  await mac.update({ data: remoteBytes(data) });
  return (await mac.doFinal()).data;
}
function encodeSegment(value: string): string {
  return encodeURIComponent(value).replace(/[!'()*]/g, (c: string) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`);
}
export async function s3Request(config: S3Config, method: http.RequestMethod, body?: string, etag?: string): Promise<RemoteResponse> {
  const endpoint = remoteEndpoint(config.endpoint);
  const segments = config.key.replace(/^\/+/, '').split('/');
  if (!config.id || !/^[a-zA-Z0-9._-]+$/.test(config.bucket) || !/^[A-Za-z0-9-]+$/.test(config.region) || !config.secret || !segments.join('') || segments.some((s: string) => s === '.' || s === '..')) {
    throw new Error('请填写完整有效的 S3 连接、对象路径和密钥');
  }
  const path = endpoint.pathname.replace(/\/+$/, '') + '/' + [config.bucket].concat(segments).map(encodeSegment).join('/');
  const stamp = new Date().toISOString().replace(/[-:]/g, '').replace(/\.\d{3}/, '');
  const day = stamp.slice(0, 8);
  const hash = await sha256(body ?? '');
  const headers: Record<string, string> = { 'host': endpoint.host, 'x-amz-content-sha256': hash, 'x-amz-date': stamp };
  if (method === http.RequestMethod.PUT) {
    if (etag === undefined) { throw new Error('缺少条件写入标识'); }
    headers[etag ? 'if-match' : 'if-none-match'] = etag || '*';
    headers['content-type'] = 'application/json; charset=utf-8';
  }
  const names = Object.keys(headers).sort();
  const signed = names.join(';');
  const canonical = `${method}\n${path}\n\n${names.map((n: string) => `${n}:${headers[n]}\n`).join('')}\n${signed}\n${hash}`;
  const scope = `${day}/${config.region}/s3/aws4_request`;
  let key = await hmac(remoteBytes('AWS4' + config.secret), day);
  for (const part of [config.region, 's3', 'aws4_request']) { key = await hmac(key, part); }
  const signature = hexadecimal(await hmac(key, `AWS4-HMAC-SHA256\n${stamp}\n${scope}\n${await sha256(canonical)}`));
  headers['Authorization'] = `AWS4-HMAC-SHA256 Credential=${config.id}/${scope}, SignedHeaders=${signed}, Signature=${signature}`;
  return remoteRequest(`${endpoint.protocol}//${endpoint.host}${path}`, method, headers, body);
}
