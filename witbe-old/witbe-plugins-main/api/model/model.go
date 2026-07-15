package model

import (
	"fmt"
	"strings"
)

// returned error type from Witbe
type WitbeHttpError struct {
	Errors []string `json:"errors"`
}

func (witbeError WitbeHttpError) Error() string {
	errors := strings.Join(witbeError.Errors, ", ")
	return fmt.Sprintf("Witbe http errors : %v", errors)
}

type CentreonHttpError struct {
	Code    int    `json:"code"`
	Message string `json:"message"`
}

func (centreonError CentreonHttpError) Error() string {
	return fmt.Sprintf("Centreon http errors : %v", centreonError.Message)
}
