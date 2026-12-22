class_name SelfDeclaredAgeVerifier
extends AgeVerifier
## Autodeclaração, apenas para desenvolvimento. Não comprova a idade.

const MINIMUM_AGE := 18
const MAXIMUM_AGE := 120
const DAYS_IN_MONTH: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]


func verify(day: int, month: int, year: int) -> void:
	completed.emit(evaluate(day, month, year, Time.get_date_dict_from_system()))


static func evaluate(day: int, month: int, year: int, today: Dictionary) -> Result:
	if not _is_valid_date(day, month, year):
		return Result.INVALID
	var age: int = today.year - year
	if today.month < month or (today.month == month and today.day < day):
		age -= 1
	if age < 0 or age > MAXIMUM_AGE:
		return Result.INVALID
	return Result.APPROVED if age >= MINIMUM_AGE else Result.DENIED


static func _is_valid_date(day: int, month: int, year: int) -> bool:
	if month < 1 or month > 12 or day < 1:
		return false
	var limit := DAYS_IN_MONTH[month - 1]
	if month == 2 and (year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)):
		limit = 29
	return day <= limit
