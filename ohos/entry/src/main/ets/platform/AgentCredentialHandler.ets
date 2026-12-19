import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  BinaryMessenger,
  MethodCall,
  MethodChannel,
  MethodResult
} from '@ohos/flutter_ohos';

const CHANNEL = 'qinghui/agent_credentials';
const ALIAS_PREFIX = 'qinghui.agent.credential.v1:';
const NOT_FOUND_CODE = 24000002;

function aliasBytes(key: string): Uint8Array {
  return util.TextEncoder.create('utf-8').encodeInto(ALIAS_PREFIX + key);
}

function selector(key: string): asset.AssetMap {
  const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
  query.set(asset.Tag.ALIAS, aliasBytes(key));
  return query;
}

function readQuery(key: string): asset.AssetMap {
  const query = selector(key);
  query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
  return query;
}

function errorCode(error: Object): number {
  const businessError = error as BusinessError;
  return typeof businessError.code === 'number' ? businessError.code : -1;
}

function errorMessage(error: Object): string {
  const businessError = error as BusinessError;
  return typeof businessError.message === 'string' && businessError.message.length > 0
    ? businessError.message
    : 'credential operation failed';
}

export class AgentCredentialHandler {
  private readonly channel: MethodChannel;

  constructor(engine: BinaryMessenger) {
    this.channel = new MethodChannel(engine, CHANNEL);
    this.channel.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult): void => {
        this.onMethodCall(call, result);
      }
    });
  }

  private onMethodCall(call: MethodCall, result: MethodResult): void {
    const keyArg: ESObject = call.argument('key');
    const key: string = typeof keyArg === 'string' ? keyArg.trim() : '';
    if (key.length === 0 || key.length > 128) {
      result.error('bad_key', 'Invalid credential key', null);
      return;
    }
    if (call.method === 'read') {
      this.read(key)
        .then((value: string | null) => result.success(value))
        .catch((error: BusinessError) => {
          result.error('credential_error', error.message, null);
        });
      return;
    }
    if (call.method === 'write') {
      const valueArg: ESObject = call.argument('value');
      const value: string = typeof valueArg === 'string' ? valueArg : '';
      this.write(key, value)
        .then(() => result.success(null))
        .catch((error: BusinessError) => {
          result.error('credential_error', error.message, null);
        });
      return;
    }
    if (call.method === 'delete') {
      this.delete(key)
        .then(() => result.success(null))
        .catch((error: BusinessError) => {
          result.error('credential_error', error.message, null);
        });
      return;
    }
    result.notImplemented();
  }

  private async write(key: string, value: string): Promise<void> {
    if (value.length > 16 * 1024) {
      throw new Error('Credential is too large');
    }
    const attributes: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    attributes.set(asset.Tag.ALIAS, aliasBytes(key));
    attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    attributes.set(
      asset.Tag.SECRET,
      util.TextEncoder.create('utf-8').encodeInto(value)
    );
    attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    await asset.add(attributes);
  }

  private async read(key: string): Promise<string | null> {
    try {
      const values = await asset.query(readQuery(key));
      if (values.length === 0) return null;
      const secret = values[0].get(asset.Tag.SECRET);
      if (!(secret instanceof Uint8Array) || secret.length === 0) return null;
      return util.TextDecoder.create('utf-8').decodeToString(secret);
    } catch (error) {
      if (errorCode(error as Object) === NOT_FOUND_CODE) return null;
      throw new Error(errorMessage(error as Object));
    }
  }

  private async delete(key: string): Promise<void> {
    try {
      await asset.remove(selector(key));
    } catch (error) {
      if (errorCode(error as Object) !== NOT_FOUND_CODE) {
        throw new Error(errorMessage(error as Object));
      }
    }
  }
}
