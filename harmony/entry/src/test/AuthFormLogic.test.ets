import { describe, expect, it } from '@ohos/hypium';
import {
  AuthFormErrors,
  AuthFormInput,
  AuthFormMode,
  apiBaseUrl,
  authErrorText,
  firstLoginNeedsMergeChoice,
  isValidEmail,
  isValidPassword,
  isValidServerUrl,
  normalizeServerUrl,
  utf8ByteLength,
  validateAuthForm
} from '../main/ets/data/AuthFormLogic';

export default function authFormLogicTest() {
  describe('AuthFormLogic', () => {
    it('normalizesServerAndAppendsApiPath', 0, () => {
      expect(normalizeServerUrl(' https://tasks.example.com/v1/ '))
        .assertEqual('https://tasks.example.com');
      expect(apiBaseUrl('http://10.0.2.2:8787/'))
        .assertEqual('http://10.0.2.2:8787/v1');
    });

    it('acceptsOnlyHttpServerUrls', 0, () => {
      expect(isValidServerUrl('https://tasks.example.com')).assertTrue();
      expect(isValidServerUrl('http://127.0.0.1:8787')).assertTrue();
      expect(isValidServerUrl('ftp://tasks.example.com')).assertFalse();
      expect(isValidServerUrl('tasks.example.com')).assertFalse();
      expect(isValidServerUrl('https://')).assertFalse();
    });

    it('validatesEmailAndPasswordByteRange', 0, () => {
      expect(isValidEmail('owner@example.com')).assertTrue();
      expect(isValidEmail('owner@localhost')).assertFalse();
      expect(utf8ByteLength('密码')).assertEqual(6);
      expect(isValidPassword('12345678')).assertTrue();
      expect(isValidPassword('1234567')).assertFalse();
      expect(isValidPassword('密码123456')).assertTrue();
    });

    it('requiresDisplayNameForRegistrationOnly', 0, () => {
      const loginInput = new AuthFormInput(
        'https://tasks.example.com',
        'owner@example.com',
        '12345678',
        ''
      );
      const loginErrors = validateAuthForm(AuthFormMode.login, loginInput);
      expect(loginErrors.displayName.length).assertEqual(0);
      const registerErrors = validateAuthForm(AuthFormMode.register, loginInput);
      expect(registerErrors.displayName.length > 0).assertTrue();
    });

    it('promptsFirstLoginMergeOnlyForExistingAccountsWithLocalTasks', 0, () => {
      expect(firstLoginNeedsMergeChoice(AuthFormMode.login, false, 3)).assertTrue();
      expect(firstLoginNeedsMergeChoice(AuthFormMode.register, false, 3)).assertFalse();
      expect(firstLoginNeedsMergeChoice(AuthFormMode.login, false, 0)).assertFalse();
      expect(firstLoginNeedsMergeChoice(AuthFormMode.login, true, 3)).assertFalse();
    });

    it('returnsActionableChineseErrors', 0, () => {
      const errors: AuthFormErrors = validateAuthForm(
        AuthFormMode.login,
        new AuthFormInput('bad', 'bad', 'short', '')
      );
      expect(errors.hasError()).assertTrue();
      expect(authErrorText(401, 'UNAUTHORIZED').includes('账号或密码')).assertTrue();
      expect(authErrorText(429, 'RATE_LIMITED').includes('稍后')).assertTrue();
      expect(authErrorText(409, 'EMAIL_EXISTS').includes('已注册')).assertTrue();
      expect(authErrorText(0, '', true).includes('本机')).assertTrue();
    });

  });
}
