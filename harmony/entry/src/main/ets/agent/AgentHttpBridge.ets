import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';

/**
 * Forwards the runtime's fetch implementation to Harmony's streaming HTTP API.
 * The runtime receives base64 chunks through QhHostHttp.dispatch and rebuilds a
 * ReadableStream, so Pi parses SSE exactly as it does on the network.
 */
export class AgentHttpBridge {
  private post: (event: string) => void;
  private requests: Map<string, http.HttpRequest> = new Map<string, http.HttpRequest>();

  constructor(post: (event: string) => void) {
    this.post = post;
  }

  start(requestId: string, method: string, url: string, headersJson: string, body: string | null): void {
    // The runtime may only reach model APIs: reject plain HTTP and non-HTTP schemes so an
    // injected URL cannot send the stored API key over an insecure channel.
    if (!url.startsWith('https://')) {
      this.emitError(requestId, '只允许 HTTPS 模型接口');
      return;
    }
    if (body !== null && body.length > 2 * 1024 * 1024) {
      this.emitError(requestId, '请求体过大');
      return;
    }
    const request = http.createHttp();
    this.requests.set(requestId, request);
    const options: http.HttpRequestOptions = {
      method: method.toUpperCase() === 'GET' ? http.RequestMethod.GET : http.RequestMethod.POST,
      header: JSON.parse(headersJson) as Record<string, string>,
      connectTimeout: QhControlPolicy.agentConnectTimeoutSeconds * 1000,
      readTimeout: QhControlPolicy.agentReadTimeoutSeconds * 1000,
      usingCache: false,
      expectDataType: http.HttpDataType.ARRAY_BUFFER
    };
    if (body !== null && body.length > 0) {
      options.extraData = body;
    }
    request.on('headersReceive', (headers: Object) => {
      let values: Record<string, string> = {};
      // Harmony may hand headers as a non-map object; the runtime only needs a JSON object,
      // so a failed conversion degrades to empty headers instead of aborting the stream.
      try {
        values = JSON.parse(JSON.stringify(headers)) as Record<string, string>;
      } catch (_) {
        values = {};
      }
      this.emit({
        'type': 'headers',
        'requestId': requestId,
        'status': 200,
        'headers': values
      });
    });
    request.on('dataReceive', (data: ArrayBuffer) => {
      const bytes = new Uint8Array(data);
      const encoded = new util.Base64Helper().encodeToStringSync(bytes);
      this.emit({
        'type': 'chunk',
        'requestId': requestId,
        'data': encoded
      });
    });
    request.on('dataEnd', () => {
      // Completion is emitted when requestInStream resolves with the real status code.
    });
    request.requestInStream(url, options).then((status: number) => {
      this.requests.delete(requestId);
      if (status >= 400) {
        this.emitError(requestId, `模型接口返回 HTTP ${status}`);
      } else {
        this.emit({ 'type': 'end', 'requestId': requestId });
      }
      request.destroy();
    }).catch((error: Object) => {
      this.requests.delete(requestId);
      this.emitError(requestId, error instanceof Error ? error.message : String(error));
      request.destroy();
    });
  }

  cancel(requestId: string): void {
    const request = this.requests.get(requestId);
    if (request !== undefined) {
      this.requests.delete(requestId);
      request.destroy();
    }
  }

  private emitError(requestId: string, message: string): void {
    this.emit({ 'type': 'error', 'requestId': requestId, 'message': message });
  }

  private emit(value: Record<string, Object>): void {
    this.post(JSON.stringify(value));
  }
}
