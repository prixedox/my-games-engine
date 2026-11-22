class_name Wallet
extends RefCounted
## The player's cash in Kčs.

var money: int


func _init(start := 500) -> void:
	money = start


## Spends `amount` if there is enough; false and no change otherwise.
func pay(amount: int) -> bool:
	if amount > money:
		return false
	money -= amount
	return true


## Takes `amount`, or everything if there is less.
func penalise(amount: int) -> void:
	money = maxi(money - amount, 0)


func earn(amount: int) -> void:
	money += amount
