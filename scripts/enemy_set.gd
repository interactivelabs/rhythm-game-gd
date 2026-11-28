class_name EnemySet
extends Resource
## The enemy types of one level. EnemyPool picks the set for the current level
## (GameManager.level), so each level can look different while the difficulty
## comes only from the speed-up. See resources/enemies/sets/.

@export var enemies: Array[EnemyData] = []
