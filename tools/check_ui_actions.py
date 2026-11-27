"""Verify product actions at their production handlers, state branches and terminal hosts."""
import json
import re
from functools import lru_cache

# Keep a literal as one token: a label, comment or debug string cannot act as a component call.
LEXER = re.compile(r'''(?<=[(=,:!])\s*/(?![/*])(?:\\.|\[(?:\\.|[^\]\\])*\]|[^/\n\\])+/[gimsuy]*|//[^\n]*|/\*[\s\S]*?\*/|"""[\s\S]*?"""|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|`(?:\\.|[^`\\])*`|\w+|[^\s]''')
PAIRS = {'(': ')', '{': '}', '[': ']'}
SOURCE_DIRS = {'android': 'app/src/main/java/com/qinghui/tasks', 'harmony': 'harmony/entry/src/main/ets'}


@lru_cache(maxsize=None)
def tokens(text):
    return tuple(word for word in LEXER.findall(text) if not word.startswith(('//', '/*')))


def locations(words, fragment):
    pattern = tokens(fragment)
    if not pattern:
        raise ValueError('空的调用或范围')
    return [i for i, word in enumerate(words)
            if word == pattern[0] and words[i:i + len(pattern)] == pattern]


def close_at(words, start):
    depth = 0
    opening = words[start]
    for i in range(start, len(words)):
        if words[i] == opening:
            depth += 1
        elif words[i] == PAIRS[opening]:
            depth -= 1
            if depth == 0:
                return i
    raise ValueError('源码范围缺少右括号')


def block(words, marker):
    positions = locations(words, marker)
    if len(positions) != 1:
        raise ValueError(f'范围 {marker!r} 命中 {len(positions)} 处')
    start = positions[0] + len(tokens(marker)) - 1
    if words[start] not in PAIRS:
        raise ValueError(f'范围必须以下一层的左括号结尾：{marker}')
    return words[start + 1:close_at(words, start)]


@lru_cache(maxsize=None)
def function_body(path, name):
    source = path.read_text()
    words = tokens(source)
    if path.suffix == '.kt':
        # Project dialogs and buttons often use short import aliases.
        aliases = dict((alias, original) for original, alias in re.findall(
            r'^import\s+[\w.]+\.(\w+)\s+as\s+(\w+)', source, re.M))
        words = tuple(aliases.get(w, w) for w in words)
        starts = locations(words, f'fun {name}(')
        offset = 2
    else:
        owner, method = name.split('.', 1)
        words = block(words, f'struct {owner} {{')
        # Only declarations at the root of the ArkUI struct count.
        depth, starts = 0, []
        for index, word in enumerate(words):
            if not depth and words[index:index + 2] == (method, '('):
                starts.append(index)
            depth += int(word in PAIRS) - int(word in PAIRS.values())
        offset = 1
    if len(starts) != 1:
        raise ValueError(f'{name} 声明命中 {len(starts)} 处')
    i = close_at(words, starts[0] + offset) + 1
    while i < len(words) and words[i] not in ('{', '='):
        i += 1
    if i >= len(words):
        raise ValueError(f'{name} 无实现')
    if words[i] == '=':
        # Compose expression bodies commonly wrap their content in a single trailing lambda.
        begin = i + 1
        i = begin
        while i < len(words) and words[i] not in ('(', '{'):
            i += 1
        end = close_at(words, i)
        if end + 1 < len(words) and words[end + 1] == '{':
            end = close_at(words, end + 1)
        return words[begin:end + 1]
    return words[i + 1:close_at(words, i)]


FORM = 'QhFormHost({'


def form_arguments(words):
    for start in locations(words, FORM):
        brace = start + len(tokens(FORM)) - 1
        yield words[brace + 1:close_at(words, brace)]


def verify_backdrop(platform, source, value):
    if platform == 'harmony':
        marker = 'dismissOnBackdrop: ' + str(value).lower()
        if any(locations(args, marker) for args in form_arguments(source)):
            return
    else:
        hosts = locations(source, 'QhBottomFormHost(')
        if len(hosts) == 1:
            start = hosts[0] + 1
            args = source[start + 1:close_at(source, start)]
            if locations(args, 'dismissOnBackdrop = ' + str(value).lower()):
                return
        viewports = []
        for component in ('Box(', 'BoxWithConstraints('):
            for index in locations(source, component):
                arguments = source[index + 2:close_at(source, index + 1)]
                if locations(arguments, 'contentAlignment = Alignment.BottomCenter') and locations(arguments, 'Modifier.fillMaxSize()'):
                    viewports.append(arguments)
        if len(viewports) == 1 and bool(locations(viewports[0], 'onClick = onDismiss')) == value:
            return
    raise ValueError(f'点击表单以外的空白处，预期关闭={value}')


def verify_actions(root, platform, presentations, spec):
    errors = []
    base = root / SOURCE_DIRS[platform]
    registered_forms = set()
    scenes = {**presentations['scenes'], **presentations['additional']}
    if 'sceneOnly' in spec:
        covered = {action['scene'] for action in spec['actions'].values()}
        declared = set(spec['sceneOnly'])
        missing = set(scenes) - declared - covered
        stale = declared - (set(scenes) - covered)
        if missing or stale:
            errors.append(f'新场景需要登记生产动作或明确无可操作入口；缺少 {sorted(missing)}，过期 {sorted(stale)}')
    for key, action in spec['actions'].items():
        try:
            scene = scenes[action['scene']]
            kind = action['presentation']
            if action.get('sceneRoot') and scene['presentation'] != kind:
                raise ValueError(f"主入口登记 {scene['presentation']} 与生产动作 {kind} 不同")
            route = action[platform]
            if not route:
                raise ValueError('动作缺少平台路径')
            for step in route:
                unit, *scopes, expected = step
                filename, name = unit.rsplit('#', 1)
                words = function_body(base / filename, name)
                for marker in scopes:
                    words = block(words, marker)
                if not locations(words, expected):
                    raise ValueError(f'{unit} 的 {scopes or [name]} 未接到 {expected}')
            # A declared presentation must terminate at a supported platform implementation.
            # For parameterized hosts the marker includes its explicit presentation argument.
            if 'dismissOnBackdrop' in action:
                verify_backdrop(platform, function_body(base / filename, name), action['dismissOnBackdrop'])
            hosts = spec['hosts'][kind][platform]
            terminal = ''.join(scopes[-1:]) + expected
            if platform == 'harmony' and FORM in terminal:
                if scopes and scopes[-1] == FORM:
                    registered_forms.add((filename, words))
                else:
                    prefix = tokens(expected)[len(tokens(FORM)):]
                    registered_forms.update((filename, args) for args in form_arguments(words) if args[:len(prefix)] == prefix)
            if not any(locations(tokens(terminal), marker) for marker in hosts):
                raise ValueError(f'{expected} 不是 {kind} 的受支持宿主')
        except (KeyError, ValueError, IndexError, OSError) as error:
            errors.append(f'{key}（{action.get("label", key)}）：{error}')
    if platform == 'harmony':
        for directory in ('components', 'pages'):
            for path in sorted((base / directory).glob('*.ets')):
                source = path.read_text()
                if 'QhFormHost' not in source:
                    continue
                for args in form_arguments(tokens(source)):
                    relative = path.relative_to(base).as_posix()
                    if (relative, args) not in registered_forms:
                        errors.append(f'{relative} 有未登记用户动作的 QhFormHost：' + ' '.join(args[:16]))
        host = base / 'components/QhFormHost.ets'
        if registered_forms:
            try:
                body = function_body(host, 'QhFormHost.build')
                bottom = block(body, "if (this.presentation === 'sheet') {")
                centered = block(body, 'else {')
                if not locations(bottom, 'QhModalFrame({ dark: this.dark, bottom: true') or not locations(centered, 'QhContentDialog('):
                    errors.append('公共表单宿主必须分别把 sheet 交给底部动效、dialog 交给居中对话框')
            except (ValueError, OSError) as error:
                errors.append(f'公共表单宿主：{error}')
    return errors
