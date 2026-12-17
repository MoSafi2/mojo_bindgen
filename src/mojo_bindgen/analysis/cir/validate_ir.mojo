"""Fail-fast source invariants, with independent owning-cycle validation."""
from ...ir import *
from ..traversal import (
    decl_id,
    iter_decl_referenced_types,
    iter_decl_const_exprs,
    validate_expression,
)
from ..type_walk import validate_type_tree, iter_type_nodes, TypeWalkOptions
from ..calling_convention import require_c_calling_convention
from ..common import quoted


struct ValidateIRPass:
    def __init__(out self):
        pass

    def run(self, unit: Unit) raises -> Unit:
        self.check(unit)
        return unit.copy()

    def check(self, unit: Unit) raises:
        var ids = Dict[String, Int]()
        for index in range(len(unit.decls)):
            ref decl = unit.decls[index]
            var key = decl_id(decl)
            if case .some(id) = key:
                if id in ids and not equal(decl, unit.decls[ids[id]]):
                    raise Error("duplicate decl_id " + quoted(id) + " in Unit")
                ids[id] = index
            match decl:
                case .function(v):
                    require_c_calling_convention(v.calling_convention)
                case .struct_decl(v):
                    if not v.decl_id.byte_length():
                        raise Error("struct " + quoted(v.name) + " is missing decl_id")
                case .typedef(v):
                    if not v.decl_id.byte_length():
                        raise Error("typedef " + quoted(v.name) + " is missing decl_id")
                case _:
                    pass
        for decl in unit.decls:
            for expr in iter_decl_const_exprs(decl):
                validate_expression(expr.ptr()[])
            for t in iter_decl_referenced_types(decl):
                validate_type_tree(t.ptr()[])
                for node in iter_type_nodes(
                    t.ptr()[], TypeWalkOptions(descend_vector_element=True)
                ):
                    var name: String
                    var key: String
                    var tag: String
                    match node.ptr()[]:
                        case .c_function_ptr(v):
                            require_c_calling_convention(v.calling_convention)
                            continue
                        case .type_ref(v):
                            name = v.name.copy()
                            key = v.decl_id.copy()
                            tag = "TypeRef"
                        case .struct_ref(v):
                            name = v.name.copy()
                            key = v.decl_id.copy()
                            tag = "StructRef"
                        case .opaque_record_ref(v):
                            name = v.name.copy()
                            key = v.decl_id.copy()
                            tag = "OpaqueRecordRef"
                        case _:
                            continue
                    if not key.byte_length():
                        raise Error(tag + " " + quoted(name) + " is missing decl_id")
