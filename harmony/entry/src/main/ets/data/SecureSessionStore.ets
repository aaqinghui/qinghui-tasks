import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';

const TOKEN_ALIAS: string = 'qinghui_http_session_v1';
const NOT_FOUND_CODE: number = 24000002;

export class SecureTokenResult {
  token: string = '';
  found: boolean = false;
  error: string = '';

  constructor(token: string = '', found: boolean = false, error: string = '') {
    this.token = token;
    this.found = found;
    this.error = error;
  }
}

function aliasBytes(alias: string): Uint8Array {
  return util.TextEncoder.create('utf-8').encodeInto(alias);
}

function tokenSelector(alias: string): asset.AssetMap {
  const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
  query.set(asset.Tag.ALIAS, aliasBytes(alias));
  return query;
}

function tokenQuery(alias: string): asset.AssetMap {
  const query = tokenSelector(alias);
  query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
  return query;
}

function errorCode(error: Object): number {
  const businessError = error as BusinessError;
  return typeof businessError.code === 'number' ? businessError.code : -1;
}

export class SecureSessionStore {
  private static instance: SecureSessionStore | undefined = undefined;

  private readonly alias: string;
  constructor(alias: string = TOKEN_ALIAS) { this.alias = alias; }

  static shared(): SecureSessionStore {
    if (SecureSessionStore.instance === undefined) {
      SecureSessionStore.instance = new SecureSessionStore();
    }
    return SecureSessionStore.instance;
  }

  async save(token: string): Promise<void> {
    if (token.length === 0) {
      throw new Error('Session token is empty');
    }
    const attributes: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    attributes.set(asset.Tag.ALIAS, aliasBytes(this.alias));
    attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    attributes.set(
      asset.Tag.SECRET,
      util.TextEncoder.create('utf-8').encodeInto(token)
    );
    attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    await asset.add(attributes);
  }

  async read(): Promise<SecureTokenResult> {
    try {
      const values = await asset.query(tokenQuery(this.alias));
      if (values.length === 0) {
        return new SecureTokenResult('', false, '');
      }
      const secret = values[0].get(asset.Tag.SECRET);
      if (!(secret instanceof Uint8Array) || secret.length === 0) {
        return new SecureTokenResult('', false, '安全会话数据不完整，请重新登录。');
      }
      const token = util.TextDecoder.create('utf-8').decodeToString(secret);
      return token.length > 0
        ? new SecureTokenResult(token, true, '')
        : new SecureTokenResult('', false, '安全会话数据为空，请重新登录。');
    } catch (error) {
      if (errorCode(error) === NOT_FOUND_CODE) {
        return new SecureTokenResult('', false, '');
      }
      return new SecureTokenResult('', false, '无法读取安全会话，可重试或重新登录；本地任务未受影响。');
    }
  }

  async clear(): Promise<void> {
    try {
      await asset.remove(tokenSelector(this.alias));
    } catch (error) {
      if (errorCode(error) !== NOT_FOUND_CODE) {
        throw new Error('Secure session removal failed');
      }
    }
  }
}
