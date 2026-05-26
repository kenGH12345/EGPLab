# D4 Contract — 配置、持久化、协议与容错

## §8 配置与数据驱动
- file-naming: Files use camelCase/snake_case naming convention
- directory-organization: Flat directory structure
- paradigm: Class-heavy OOP style
- module-exports: Modules export classes or functions as primary API surface

## §9 持久化与存档
- Unity client persistence may span local cache, PlayerPrefs/JSON-style state and server-authoritative feature data; verify module owner before changing state writes.

## §15 协议与契约定义
- Protocol contracts require project-specific verification.

## §M-1 错误处理与容错
- Error-handling strategy should be verified from source before critical changes.