extends Node
## Autoload "AttackTokens": limits simultaneous attackers.
var max_tokens: int = 2
var _holders: Array[Node] = []

func request(who: Node) -> bool:
	_holders = _holders.filter(func(n): return is_instance_valid(n))
	if _holders.has(who): return true
	if _holders.size() < max_tokens:
		_holders.append(who)
		return true
	return false

func release(who: Node) -> void:
	_holders.erase(who)
