package main

import (
	"testing"

	"github.com/stretchr/testify/assert"
)

func TestGetLastRunUuid(t *testing.T) {
	tests := getLastRunUuidTest()

	for _, test := range tests {
		lastRunUuid := test.instances.GetLastRunUuid()
		assert.Equal(t, lastRunUuid, test.wantRunUuid, "RunUuid should be equal")
	}
}

type testGetLastRunUuidTest struct {
	instances   Instances
	wantRunUuid string
}

func getLastRunUuidTest() []testGetLastRunUuidTest {
	tests := []testGetLastRunUuidTest{
		{
			instances:   instances1,
			wantRunUuid: "2",
		},
		{
			instances:   instances2,
			wantRunUuid: "3",
		},
		{
			instances:   instances3,
			wantRunUuid: "1",
		},
	}
	return tests
}

var instances1 = Instances{
	{
		Id: "1",
		RunInfos: RunInfos{
			LastRunUuid: "1",
			LastRunDate: "2023-11-09T08:20:44",
		},
	},
	{
		Id: "2",
		RunInfos: RunInfos{
			LastRunUuid: "2",
			LastRunDate: "2024-11-09T08:20:44",
		},
	},
}

var instances2 = Instances{
	{
		Id: "1",
		RunInfos: RunInfos{
			LastRunUuid: "1",
			LastRunDate: "2023-11-09T08:20:44",
		},
	},
	{
		Id: "2",
		RunInfos: RunInfos{
			LastRunUuid: "2",
			LastRunDate: "2024-09-09T08:20:44",
		},
	},
	{
		Id: "3",
		RunInfos: RunInfos{
			LastRunUuid: "3",
			LastRunDate: "2024-09-09T08:20:45",
		},
	},
}
var instances3 = Instances{
	{
		Id: "1",
		RunInfos: RunInfos{
			LastRunUuid: "1",
			LastRunDate: "2023-11-09T08:20:44",
		},
	},
}
