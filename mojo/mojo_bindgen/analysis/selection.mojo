"""Choose declaration roots, retaining their transitive dependencies in source order."""
from std.collections import Set
from ..ir import Unit
from .traversal import (
    decl_id,
    decl_name,
    iter_decl_const_exprs,
    iter_const_expr_refs,
    iter_decl_referenced_types,
    referenced_id,
)
from .type_walk import iter_type_nodes


def select_declarations(
    unit: Unit,
    public_only: Bool,
    public_ids: Set[String],
    public_symbols: Set[String],
    allow: List[String],
    block: List[String],
) raises -> Unit:
    var ids = Dict[String, List[Int]]()
    var symbols = Dict[String, List[Int]]()
    var pending = List[Int]()
    for i in range(len(unit.decls)):
        ref decl = unit.decls[i]
        var key = decl_id(decl)
        var name = decl_name(decl)
        if key:
            if key.value() not in ids:
                ids[key.value()] = List[Int]()
            ids[key.value()].append(i)
        var names: List[String] = [name.copy()]
        if case .enum_decl(v) = decl:
            for item in v.enumerants:
                names.append(item.c_name.copy())
        var matches = not len(allow)
        for symbol in names:
            if symbol not in symbols:
                symbols[symbol] = List[Int]()
            symbols[symbol].append(i)
            matches = matches or symbol in allow
        if not matches or name in block:
            continue
        if not public_only or (key.value() in public_ids if key else name in public_symbols):
            pending.append(i)
    var kept = Set[Int]()
    while len(pending):
        var i = pending.pop()
        if i in kept:
            continue
        kept.add(i)
        ref decl = unit.decls[i]
        for t in iter_decl_referenced_types(decl):
            for node in iter_type_nodes(t[]):
                var key = referenced_id(node[])
                if key and key.value() in ids:
                    pending.extend(ids[key.value()].copy())
        for expr in iter_decl_const_exprs(decl):
            for symbol in iter_const_expr_refs(expr[]):
                if symbol in symbols:
                    pending.extend(symbols[symbol].copy())
    var result = unit.empty_like()
    for i in range(len(unit.decls)):
        if i in kept:
            result.decls.append(unit.decls[i].copy())
    return result^
