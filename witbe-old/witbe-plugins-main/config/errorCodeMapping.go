package config

type ErrorCodeMapping map[int]int

// map witbe error code to centreon error code
var WitbeErrorCodeMapping ErrorCodeMapping = ErrorCodeMapping{
	10052: 2,
	10001: 1,
	-212:  2,
}
