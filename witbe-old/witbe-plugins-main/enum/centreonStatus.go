package enum

type CentreonStatus int

const (
	OK CentreonStatus = iota
	WARNING
	CRITICAL
	UNKNOWN
)

var centreonStatusName = map[CentreonStatus]string{
	OK:       "OK",
	WARNING:  "WARNING",
	CRITICAL: "CRITICAL",
	UNKNOWN:  "UNKNOWN",
}

func (cs CentreonStatus) String() string {
	return centreonStatusName[cs]
}

func (cs CentreonStatus) Code() int {
	return int(cs)
}

func IsValidCentreonStatus(code int) bool {
	switch CentreonStatus(code) {
	case OK, WARNING, CRITICAL, UNKNOWN:
		return true
	default:
		return false
	}
}
