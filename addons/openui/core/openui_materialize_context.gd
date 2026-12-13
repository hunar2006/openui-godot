class_name OpenUIMaterializeContext
extends RefCounted
## State shared while one parse result is materialized (lang-core's
## MaterializeCtx): the symbol table, the component catalog, and the errors
## and unresolved references collected along the way.

const MAX_DEPTH := 128

## Statement id -> AST of its expression.
var syms: Dictionary = {}
## Component name -> {"params": Array of param defs}. Empty means "no catalog".
var cat: Dictionary = {}
var has_catalog := false
## Callable name -> call def (builtins plus registered functions and actions).
var call_defs: Dictionary = {}
var errors: Array = []
var unres: Array = []
## Statement ids being resolved right now (cycle guard).
var visited: Dictionary = {}
var partial := false
var current_statement_id: Variant = null
## Statement ids not reached from root yet (they become "orphaned").
var unreached: Dictionary = {}
var memo: Dictionary = {}
## Current AST recursion depth (malformed/adversarial nesting guard).
var depth := 0


func has_component(name: String) -> bool:
	return cat.has(name)


func is_runtime_call(name: String) -> bool:
	return call_defs.has(name) or OpenUIBuiltins.is_reserved(name)


## Runs `fn` with `id` as the current statement, so errors are attributed to it.
func with_statement(id: Variant, fn: Callable) -> Variant:
	var prev: Variant = current_statement_id
	current_statement_id = id
	var result: Variant = fn.call()
	current_statement_id = prev
	return result
