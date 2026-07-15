package format

import (
	"fmt"
	"strconv"
	"strings"

	"gitlab.intranet.opt/noc/witbe-plugins/config"
	"gitlab.intranet.opt/noc/witbe-plugins/enum"
)

func RemoveSpaces(value string) string {
	return strings.ReplaceAll(value, " ", "")
}

func ReplaceLastOccurence(message *string, patternToReplace string, replacement string) {
	index := strings.LastIndex(*message, patternToReplace)
	if index != -1 {
		*message = (*message)[:index] + replacement + (*message)[index+len(replacement)+1:]
	}
}

func ConcatMessageWithSeparator(message string, messageToAppend string, separator string) string {
	if message == "" {
		return messageToAppend
	}
	return fmt.Sprintf("%s%s %s", message, separator, messageToAppend)
}

func GetValidStatusCode(oldStatusCode int, newStatusCode int) (int, error) {
	var unknowStatus error = nil
	if !enum.IsValidCentreonStatus(newStatusCode) {
		hasMapping := false
		for key, value := range config.WitbeErrorCodeMapping {
			if key == newStatusCode {
				newStatusCode = value
				hasMapping = true
				break
			}
		}
		if !hasMapping {
			unknowStatus = fmt.Errorf("%s", strconv.Itoa(newStatusCode))
			newStatusCode = enum.UNKNOWN.Code()
		}
	}

	if newStatusCode == enum.UNKNOWN.Code() && oldStatusCode == enum.OK.Code() {
		return newStatusCode, unknowStatus
	}

	if oldStatusCode == enum.UNKNOWN.Code() && newStatusCode != enum.UNKNOWN.Code() && newStatusCode != enum.OK.Code() {
		return newStatusCode, unknowStatus
	}

	if oldStatusCode != enum.UNKNOWN.Code() && newStatusCode != enum.UNKNOWN.Code() && newStatusCode > oldStatusCode {
		return newStatusCode, unknowStatus
	}

	return oldStatusCode, unknowStatus
}

func GetFloatValueFromBool(boolVal bool) float64 {
	floatBool := 0.0
	if boolVal {
		floatBool = 1.0
	}
	return floatBool
}
