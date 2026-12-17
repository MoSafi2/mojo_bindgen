from ...ir import LinkMode


struct MojoEmitOptions(Copyable, Movable):
    var linking: LinkMode
    var library_path_hint: Optional[String]
    var module_comment: Bool
    var emit_doc_comments: Bool
    var warn_abi: Bool
    var strict_abi: Bool

    def __init__(
        out self,
        linking: LinkMode = LinkMode.EXTERNAL_CALL,
        var library_path_hint: Optional[String] = {},
        module_comment: Bool = True,
        emit_doc_comments: Bool = True,
        warn_abi: Bool = True,
        strict_abi: Bool = False,
    ):
        self.linking = linking
        self.library_path_hint = library_path_hint^
        self.module_comment = module_comment
        self.emit_doc_comments = emit_doc_comments
        self.warn_abi = warn_abi
        self.strict_abi = strict_abi
