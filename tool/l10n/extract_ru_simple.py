#!/usr/bin/env python3
"""Выносит русские строковые литералы (простые и с интерполяцией) из lib/ в ARB.

Для простых строк генерирует const-константы ArbStrings.<key> (их можно
использовать в const-виджетах), для строк с интерполяцией — методы
ArbStrings.<key>(Object? p0, ...). Пропускает уже вынесенные строки,
тройные/raw-строки и склеенные последовательности с неподдерживаемыми частями.
"""
from __future__ import annotations

import json
import os
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LIB = ROOT / 'lib'
ARB = LIB / 'l10n' / 'app_ru.arb'
CONSTS = LIB / 'l10n' / 'arb_consts.dart'
CYR = re.compile(r'[А-Яа-яЁё]')


def decode_dart(raw: str) -> str:
    out = []
    i = 0
    while i < len(raw):
        ch = raw[i]
        if ch != '\\' or i + 1 >= len(raw):
            out.append(ch)
            i += 1
            continue
        nxt = raw[i + 1]
        i += 2
        mapping = {'n': '\n', 'r': '\r', 't': '\t', '\\': '\\', "'": "'", '"': '"', '$': '$'}
        if nxt in mapping:
            out.append(mapping[nxt])
        elif nxt == 'u' and i < len(raw):
            if raw[i] == '{':
                end = raw.find('}', i)
                if end > 0:
                    try:
                        out.append(chr(int(raw[i + 1:end], 16)))
                    except ValueError:
                        out.append('\\u')
                    i = end + 1
                    continue
            try:
                out.append(chr(int(raw[i:i + 4], 16)))
                i += 4
            except ValueError:
                out.append('\\u')
        else:
            out.append(nxt)
    return ''.join(out)


def dart_literal(value: str) -> str:
    out = value.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$')
    out = out.replace('\n', '\\n').replace('\r', '\\r').replace('\t', '\\t')
    return "'" + out + "'"


def skip_comment(text: str, i: int) -> int:
    n = len(text)
    if text.startswith('//', i):
        nl = text.find('\n', i)
        return n if nl < 0 else nl + 1
    if text.startswith('/*', i):
        end = text.find('*/', i + 2)
        return n if end < 0 else end + 2
    return i


def parse_quoted(text: str, start: int, quote: str):
    """Разбирает строку в кавычках quote. Возвращает (end, parts|None, closed).

    parts — список ('text', value) / ('expr', source). None — если строка
    не закрыта или содержит неподдерживаемые конструкции.
    """
    n = len(text)
    j = start + 1
    seg_start = j
    parts = []
    closed = False
    while j < n:
        ch = text[j]
        if ch == '\\':
            j += 2
            continue
        if ch == quote:
            parts.append(('text', decode_dart(text[seg_start:j])))
            j += 1
            closed = True
            break
        if ch == '\n':
            break
        if ch == '$' and j + 1 < n:
            nxt = text[j + 1]
            if nxt == '{':
                parts.append(('text', decode_dart(text[seg_start:j])))
                depth = 1
                k = j + 2
                expr_start = k
                while k < n and depth > 0:
                    if text[k] == "'":
                        nested = parse_quoted(text, k, "'")
                        k = nested[0]
                        continue
                    if text[k] == '"':
                        nested = parse_quoted(text, k, '"')
                        k = nested[0]
                        continue
                    if text.startswith('//', k) or text.startswith('/*', k):
                        k = skip_comment(text, k)
                        continue
                    if text[k] == '{':
                        depth += 1
                    elif text[k] == '}':
                        depth -= 1
                        if depth == 0:
                            break
                    k += 1
                if depth != 0:
                    return n, None, False
                expr = text[expr_start:k].strip()
                parts.append(('expr', expr))
                j = k + 1
                seg_start = j
                continue
            if nxt.isalpha() or nxt == '_':
                parts.append(('text', decode_dart(text[seg_start:j])))
                k = j + 1
                while k < n and (text[k].isalnum() or text[k] == '_'):
                    k += 1
                parts.append(('expr', text[j + 1:k]))
                j = k
                seg_start = j
                continue
        j += 1
    if not closed:
        return j, None, False
    return j, parts, True


def scan_tokens(text: str):
    tokens = []
    i = 0
    n = len(text)
    while i < n:
        if text.startswith('//', i) or text.startswith('/*', i):
            i = skip_comment(text, i)
            continue
        ch = text[i]
        if ch == '"':
            if text.startswith('"""', i):
                end = text.find('"""', i + 3)
                end = n if end < 0 else end + 3
                tokens.append({'start': i, 'end': end, 'parts': None})
                i = end
                continue
            end, parts, closed = parse_quoted(text, i, '"')
            tokens.append({'start': i, 'end': end, 'parts': parts if closed else None})
            i = end
            continue
        if text.startswith("'''", i):
            end = text.find("'''", i + 3)
            end = n if end < 0 else end + 3
            tokens.append({'start': i, 'end': end, 'parts': None})
            i = end
            continue
        if ch == 'r' and i + 1 < n and text[i + 1] in "'\"" and (
            i == 0 or not (text[i - 1].isalnum() or text[i - 1] == '_')
        ):
            quote = text[i + 1]
            if text.startswith(quote * 3, i + 1):
                end = text.find(quote * 3, i + 4)
                end = n if end < 0 else end + 3
            else:
                j = i + 2
                while j < n:
                    if text[j] == quote:
                        j += 1
                        break
                    if text[j] == '\n':
                        break
                    j += 1
                end = j
            tokens.append({'start': i, 'end': end, 'parts': None})
            i = end
            continue
        if ch in "'\"":
            end, parts, closed = parse_quoted(text, i, ch)
            tokens.append({'start': i, 'end': end, 'parts': parts if closed else None})
            i = end
            continue
        i += 1
    return tokens


def main():
    arb = json.loads(ARB.read_text(encoding='utf-8-sig'))
    existing_simple = {}
    for k, v in arb.items():
        if k.startswith('@') or not isinstance(v, str):
            continue
        if CYR.search(v) and not any(c in v for c in "\n\r{}'$") and len(v) <= 400:
            existing_simple.setdefault(v, k)
    next_index = 1
    while f'ui_{next_index}' in arb:
        next_index += 1
    message_to_key: dict[str, str] = {}
    for k, v in arb.items():
        if k.startswith('ui_') and isinstance(v, str) and re.search(r'\{p\d+\}', v):
            message_to_key.setdefault(v, k)

    files = [p for p in LIB.rglob('*.dart') if 'l10n' not in p.parts]
    part_parents: dict[str, Path] = {}
    for p in files:
        try:
            content = p.read_text(encoding='utf-8')
        except UnicodeDecodeError:
            continue
        for m in re.finditer(r"^part\s+'([^']+)'\s*;", content, re.M):
            part_parents[m.group(1)] = p

    modified: set[Path] = set()
    new_keys: list[str] = []
    stats = 0
    for p in files:
        try:
            text = p.read_text(encoding='utf-8')
        except UnicodeDecodeError:
            continue
        tokens = scan_tokens(text)
        if not tokens:
            continue
        # группируем соседние строковые литералы (разделённые только пробелами)
        groups = []
        cur = [0]
        for idx in range(1, len(tokens)):
            between = text[tokens[idx - 1]['end']:tokens[idx]['start']]
            if re.fullmatch(r'\s*', between):
                cur.append(idx)
            else:
                groups.append(cur)
                cur = [idx]
        groups.append(cur)

        edits = []
        for group in groups:
            toks = [tokens[i] for i in group]
            if any(t['parts'] is None for t in toks):
                continue
            segments = []
            for t in toks:
                for kind, val in t['parts']:
                    if kind == 'text' and segments and segments[-1][0] == 'text':
                        segments[-1] = ('text', segments[-1][1] + val)
                    else:
                        segments.append((kind, val))
            # схлопываем пустые текстовые сегменты по краям
            all_text = ''.join(val for kind, val in segments if kind == 'text')
            if not CYR.search(all_text):
                continue
            if any(
                any(c in val for c in "\n\r{}'$@")
                for kind, val in segments
                if kind == 'text'
            ):
                continue
            # убираем пустые текстовые сегменты, но сохраняем порядок expr
            exprs = [val for kind, val in segments if kind == 'expr']
            start = toks[0]['start']
            end = toks[-1]['end']
            if not exprs:
                value = all_text
                if len(value) > 400:
                    continue
                key = existing_simple.get(value)
                if key is None:
                    key = f'ui_{next_index}'
                    next_index += 1
                    existing_simple[value] = key
                    arb[key] = value
                    new_keys.append(key)
                edits.append((start, end, f'ArbStrings.{key}'))
                continue
            # формируем ICU-сообщение с плейсхолдерами p0, p1, ...
            msg_parts = []
            for kind, val in segments:
                if kind == 'text':
                    msg_parts.append(val)
                else:
                    msg_parts.append('{p' + str(len([x for x in msg_parts if x.startswith('{p')])) + '}')
            # проще: перенумеровать по порядку expr
            msg_parts = []
            expr_index = 0
            for kind, val in segments:
                if kind == 'text':
                    msg_parts.append(val)
                else:
                    msg_parts.append(f'{{p{expr_index}}}')
                    expr_index += 1
            message = ''.join(msg_parts)
            if message in message_to_key:
                key = message_to_key[message]
            else:
                key = f'ui_{next_index}'
                next_index += 1
                message_to_key[message] = key
                arb[key] = message
                arb[f'@{key}'] = {
                    'placeholders': {f'p{i}': {'type': 'String'} for i in range(len(exprs))}
                }
                new_keys.append(key)
            args = ', '.join(f'({expr})' for expr in exprs)
            edits.append((start, end, f'ArbStrings.{key}({args})'))
        if not edits:
            continue
        for start, end, replacement in reversed(edits):
            text = text[:start] + replacement + text[end:]
        p.write_text(text, encoding='utf-8')
        modified.add(p)
        stats += len(edits)

    for p in list(modified):
        parent = part_parents.get(p.name)
        if parent is not None:
            modified.add(parent)

    for p in sorted(modified):
        text = p.read_text(encoding='utf-8')
        if 'part of ' in text[:400]:
            continue
        if 'arb_consts.dart' in text:
            continue
        rel = Path(os.path.relpath(CONSTS, p.parent)).as_posix()
        import_line = f"import '{rel}';"
        matches = list(re.finditer(r"^import\s+[^;]+;\s*$", text, re.M))
        if matches:
            insert_at = matches[-1].end()
            text = text[:insert_at] + '\n' + import_line + text[insert_at:]
        else:
            text = import_line + '\n' + text
        p.write_text(text, encoding='utf-8')

    if new_keys:
        ARB.write_text(json.dumps(arb, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')

    simple_keys = []
    method_keys = []
    for k, v in arb.items():
        if k.startswith('@') or not isinstance(v, str):
            continue
        if k.startswith('ui_') and re.search(r'\{p\d+\}', v):
            meta = arb.get(f'@{k}', {})
            placeholders = list((meta.get('placeholders') or {}).keys())
            method_keys.append((k, v, placeholders))
        elif (k.startswith('ui_') or CYR.search(v)) and not any(c in v for c in "\n\r{}'$") and len(v) <= 400:
            simple_keys.append((k, v))
    lines = [
        '// Сгенерировано из lib/l10n/app_ru.arb скриптом tool/l10n/extract_ru_simple.py.',
        '// Константы и функции позволяют использовать локализованные строки без контекста.',
        '// ignore_for_file: constant_identifier_names, unnecessary_brace_in_string_interps',
        '',
        'class ArbStrings {',
        '  const ArbStrings._();',
        '',
    ]
    for k, v in simple_keys:
        if not re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]*', k):
            continue
        lines.append(f'  static const String {k} = {dart_literal(v)};')
    for k, v, placeholders in method_keys:
        if not re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]*', k):
            continue
        params = ', '.join(f'Object? {p}' for p in placeholders)
        # собираем тело строки: экранируем литералы, подставляем ${p}
        pieces = re.split(r'(\{p\d+\})', v)
        body_parts = []
        for piece in pieces:
            m = re.fullmatch(r'\{p\d+\}', piece)
            if m:
                body_parts.append('${' + piece[1:-1] + '}')
            elif piece:
                body_parts.append(
                    piece.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$')
                    .replace('\n', '\\n').replace('\r', '\\r').replace('\t', '\\t')
                )
        body = "".join(body_parts)
        lines.append(f'  static String {k}({params}) => {chr(39)}{body}{chr(39)};')
    lines.append('}')
    CONSTS.write_text('\n'.join(lines) + '\n', encoding='utf-8')
    print(f'replaced {stats} sequences in {len(modified)} files; new ARB keys: {len(new_keys)}')


if __name__ == '__main__':
    main()
