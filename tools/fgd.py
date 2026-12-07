#!/usr/bin/env python3
"""fgd.py — парсер FGD (Forge Game Data) определений entity для Source 1 / Garry's Mod.

Поддерживает:
  * @include "file.fgd" (рекурсивно, относительно каталога текущего файла);
  * @PointClass / @SolidClass / @BaseClass / @NPCClass и др. директивы;
  * base(A, B, ...) — наследование, разрешение рекурсивно;
  * input / output / свойства key(type) : ... ;
  * spawnflags(flags) = [ bit : "label" : default ... ];
  * многострочные описания через '+'.

Используется vmf_lint.py для проверки, что output/input из connections
реально существуют у entity.
"""

from __future__ import annotations

import re
from pathlib import Path
from typing import Dict, List, Optional, Set, Union


# ---------------------------------------------------------------------------
# Токенизация
# ---------------------------------------------------------------------------


def _strip_comments(text: str) -> str:
    """Удалить // ... вне строковых литералов (сохраняя переводы строк)."""
    out = []
    i, n = 0, len(text)
    in_str = False
    while i < n:
        c = text[i]
        if in_str:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
            out.append(c)
            i += 1
            continue
        if c == "/" and text.startswith("//", i):
            j = text.find("\n", i)
            if j < 0:
                break
            out.append("\n")
            i = j + 1
            continue
        out.append(c)
        i += 1
    return "".join(out)


_TOKEN_RE = re.compile(
    r"""
      (?P<str>"(?:[^"\\]|\\.)*")
    | (?P<punct>[()\[\]{},:=+@])
    | (?P<word>[^\s()\[\]{},:=+@"]+)
    """,
    re.VERBOSE,
)


def _tokenize(text: str) -> List[tuple]:
    toks = []
    for m in _TOKEN_RE.finditer(text):
        if m.group("str") is not None:
            raw = m.group("str")[1:-1]
            val = raw.replace('\\"', '"').replace("\\\\", "\\")
            toks.append(("str", val))
        elif m.group("punct") is not None:
            toks.append(("punct", m.group("punct")))
        else:
            toks.append(("word", m.group("word")))
    return toks


def _unquote(s: str) -> str:
    if len(s) >= 2 and s[0] == '"' and s[-1] == '"':
        return s[1:-1].replace('\\"', '"')
    return s


# ---------------------------------------------------------------------------
# Модель данных
# ---------------------------------------------------------------------------


class FgdClass:
    __slots__ = ("name", "kind", "bases", "inputs", "outputs", "keys", "spawnflags")

    def __init__(self, name: str, kind: str):
        self.name = name
        self.kind = kind  # PointClass | SolidClass | BaseClass | ...
        self.bases: List[str] = []
        self.inputs: Set[str] = set()
        self.outputs: Set[str] = set()
        self.keys: Dict[str, str] = {}  # name -> type
        self.spawnflags: Dict[int, str] = {}

    def __repr__(self) -> str:  # pragma: no cover
        return f"<FgdClass {self.name} ({self.kind}) bases={self.bases}>"


class Fgd:
    """Набор классов + разрешение наследования."""

    def __init__(self) -> None:
        self.classes: Dict[str, FgdClass] = {}
        self._resolved: Dict[str, tuple] = {}  # name -> (inputs, outputs)

    # -- загрузка ----------------------------------------------------------
    @classmethod
    def load(cls, path: Union[str, Path]) -> "Fgd":
        fgd = cls()
        fgd._load_file(Path(path), set())
        return fgd

    def _load_file(self, path: Path, seen: Set[Path]) -> None:
        try:
            real = path.resolve()
        except OSError:
            real = path
        if real in seen:
            return
        seen.add(real)
        text = path.read_text(encoding="utf-8", errors="replace")
        self._parse_text(text, path.parent, seen)

    def _parse_text(self, text: str, base_dir: Path, seen: Set[Path]) -> None:
        text = _strip_comments(text)

        # @include
        for m in re.finditer(r'@include\s+"([^"]+)"', text):
            inc = base_dir / m.group(1)
            if inc.exists():
                self._load_file(inc, seen)

        # Вырезаем include, чтобы не мешали парсингу классов
        text = re.sub(r'@include\s+"[^"]+"\s*', "", text)

        toks = _tokenize(text)
        i, n = 0, len(toks)
        while i < n:
            kind, val = toks[i]
            if kind == "punct" and val == "@":
                # директива: слово
                if i + 1 < n and toks[i + 1][0] == "word":
                    directive = toks[i + 1][1]
                    i = self._parse_directive(toks, i + 2, directive)
                    continue
            i += 1

    # -- разбор директив ---------------------------------------------------
    def _parse_directive(self, toks: List[tuple], i: int, directive: str) -> int:
        n = len(toks)
        # Собираем заголовок до '=' на глубине 0 (вне скобок)
        header: List[tuple] = []
        depth = 0
        while i < n:
            kind, val = toks[i]
            if kind == "punct" and val in "([":
                depth += 1
            elif kind == "punct" and val in ")]":
                depth -= 1
            elif kind == "punct" and val == "=" and depth <= 0:
                break
            header.append((kind, val))
            i += 1
        if i >= n:
            return i
        i += 1  # пропускаем '='

        # Имя класса
        if i >= n or toks[i][0] != "word":
            return i
        class_name = toks[i][1]
        i += 1

        # Необязательное описание: строки/+/слова до '[' или конца
        while i < n:
            kind, val = toks[i]
            if kind == "punct" and val == "[":
                break
            if kind == "punct" and val == "@":
                break
            i += 1

        body: List[tuple] = []
        if i < n and toks[i] == ("punct", "["):
            i += 1
            depth = 1
            while i < n and depth > 0:
                kind, val = toks[i]
                if kind == "punct" and val == "[":
                    depth += 1
                elif kind == "punct" and val == "]":
                    depth -= 1
                    if depth == 0:
                        i += 1
                        break
                body.append((kind, val))
                i += 1

        is_class = directive in (
            "PointClass",
            "SolidClass",
            "BaseClass",
            "NPCClass",
            "FilterClass",
            "KeyFrameClass",
            "MoveLineClass",
            "EquipmentClass",
        )
        if not is_class:
            return i

        cls = FgdClass(class_name, directive)
        cls.bases = self._parse_bases(header)
        self._parse_body(body, cls)

        if class_name in self.classes:
            # при повторном определении объединяем
            old = self.classes[class_name]
            old.inputs |= cls.inputs
            old.outputs |= cls.outputs
            old.keys.update(cls.keys)
            old.spawnflags.update(cls.spawnflags)
            for b in cls.bases:
                if b not in old.bases:
                    old.bases.append(b)
        else:
            self.classes[class_name] = cls
        return i

    @staticmethod
    def _parse_bases(header: List[tuple]) -> List[str]:
        # ищем base ( A , B , ... )
        for idx, (kind, val) in enumerate(header):
            if kind == "word" and val == "base":
                if idx + 1 < n_of(header) and header[idx + 1] == ("punct", "("):
                    bases = []
                    j = idx + 2
                    while j < len(header) and header[j] != ("punct", ")"):
                        if header[j][0] == "word":
                            bases.append(header[j][1])
                        j += 1
                    return bases
        return []

    @staticmethod
    def _parse_body(body: List[tuple], cls: FgdClass) -> None:
        toks = body
        i, n = 0, len(toks)
        while i < n:
            kind, val = toks[i]
            if kind == "word" and val in ("input", "output"):
                which = val
                if i + 1 < n and toks[i + 1][0] == "word":
                    name = toks[i + 1][1]
                    if which == "input":
                        cls.inputs.add(name)
                    else:
                        cls.outputs.add(name)
                    i += 2
                    # пропускаем ( type ) и описание
                    i = _skip_parens(toks, i)
                    i = _skip_until_next_decl(toks, i)
                    continue
            if kind == "word" and val == "spawnflags":
                i = _parse_spawnflags(toks, i, cls)
                continue
            if (
                kind == "word"
                and i + 1 < n
                and toks[i + 1] == ("punct", "(")
                and val not in ("input", "output")
            ):
                # свойство key(type)
                key_name = val
                j = i + 2
                key_type = ""
                if j < n and toks[j][0] == "word":
                    key_type = toks[j][1]
                cls.keys[key_name] = key_type
                i += 2
                i = _skip_parens(toks, i)
                i = _skip_until_next_decl(toks, i)
                continue
            i += 1

    # -- разрешение наследования ------------------------------------------
    def resolve(self, class_name: str) -> tuple:
        """(inputs, outputs) класса со всеми предками. Циклы защищены."""
        if class_name in self._resolved:
            return self._resolved[class_name]
        inputs: Set[str] = set()
        outputs: Set[str] = set()
        self._collect(class_name, inputs, outputs, set())
        self._resolved[class_name] = (inputs, outputs)
        return (inputs, outputs)

    def _collect(self, name: str, inputs: set, outputs: set, visited: set) -> None:
        if name in visited:
            return
        visited.add(name)
        cls = self.classes.get(name)
        if cls is None:
            return
        inputs |= cls.inputs
        outputs |= cls.outputs
        for b in cls.bases:
            self._collect(b, inputs, outputs, visited)

    def has_class(self, name: str) -> bool:
        return name in self.classes


def n_of(seq) -> int:
    return len(seq)


def _skip_parens(toks: List[tuple], i: int) -> int:
    n = len(toks)
    if i < n and toks[i] == ("punct", "("):
        depth = 1
        i += 1
        while i < n and depth:
            if toks[i] == ("punct", "("):
                depth += 1
            elif toks[i] == ("punct", ")"):
                depth -= 1
            i += 1
    return i


def _skip_until_next_decl(toks: List[tuple], i: int) -> int:
    """Пропускать описание/дефолт свойства до следующего input/output/свойства/конца."""
    n = len(toks)
    while i < n:
        kind, val = toks[i]
        if kind == "word" and val in ("input", "output", "spawnflags"):
            return i
        if (
            kind == "word"
            and i + 1 < n
            and toks[i + 1] == ("punct", "(")
            and val not in ("input", "output")
        ):
            return i
        i += 1
    return i


def _parse_spawnflags(toks: List[tuple], i: int, cls: FgdClass) -> int:
    """spawnflags ( flags ) = [ bit : 'label' : default ... ]"""
    n = len(toks)
    i = _skip_parens(toks, i + 1)
    if i >= n or toks[i] != ("punct", "="):
        return i
    i += 1
    if i >= n or toks[i] != ("punct", "["):
        return i
    i += 1
    depth = 1
    while i < n and depth:
        kind, val = toks[i]
        if kind == "punct" and val == "[":
            depth += 1
        elif kind == "punct" and val == "]":
            depth -= 1
            if depth == 0:
                i += 1
                break
        elif depth == 1 and kind == "word" and val.isdigit():
            bit = int(val)
            # ожидаем ':' строку
            if i + 2 < n and toks[i + 1] == ("punct", ":") and toks[i + 2][0] == "str":
                cls.spawnflags[bit] = toks[i + 2][1]
                i += 3
                continue
        i += 1
    return i
