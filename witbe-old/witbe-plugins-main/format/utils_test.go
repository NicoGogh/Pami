package format

import (
	"fmt"
	"testing"

	"github.com/stretchr/testify/assert"
)

func TestGetValidStatusCode(t *testing.T) {
	tests := getStatusCodeTest()
	for _, test := range tests {
		statusCode, err := GetValidStatusCode(test.oldStatusCode, test.newStatusCode)
		assert.Equal(t, test.wantStatusCode, statusCode)
		assert.Equal(t, test.wantError, err)
	}
}

type validStatusCodeTest struct {
	oldStatusCode  int
	newStatusCode  int
	wantStatusCode int
	wantError      error
}

func getStatusCodeTest() []validStatusCodeTest {
	return []validStatusCodeTest{
		{
			oldStatusCode:  2,
			newStatusCode:  1,
			wantStatusCode: 2,
			wantError:      nil,
		},
		{
			oldStatusCode:  0,
			newStatusCode:  1,
			wantStatusCode: 1,
			wantError:      nil,
		},
		{
			oldStatusCode:  3,
			newStatusCode:  2,
			wantStatusCode: 2,
			wantError:      nil,
		},
		{
			oldStatusCode:  1,
			newStatusCode:  10052,
			wantStatusCode: 1,
			wantError:      nil,
		},
		{
			oldStatusCode:  0,
			newStatusCode:  10055,
			wantStatusCode: 3,
			wantError:      fmt.Errorf("%s", "10055"),
		},
	}
}
