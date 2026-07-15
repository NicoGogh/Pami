package main

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"gitlab.intranet.opt/noc/witbe-plugins/enum"
)

func TestExitCode(t *testing.T) {
	tests := getExitCodeTests()

	for _, test := range tests {
		exitCode := test.report.getExitCode()
		assert.Equal(t, test.wantExitCode, exitCode, "exit code should be equal")
	}
}

func TestOkMessage(t *testing.T) {
	tests := getOKMessageTest()

	for _, test := range tests {
		message := test.report.getOKMessage()
		assert.Equal(t, test.wantMessage, message, "Message should be equal")
	}
}

func TestErrorMessage(t *testing.T) {
	tests := getErrorMessageTest()

	for _, test := range tests {
		message := test.report.getErrorMessage()
		assert.Equal(t, test.wantMessage, message, "Message should be equal")
	}
}

type exitCodeTest struct {
	report       *Report
	wantExitCode int
}

type messageTest struct {
	report      *Report
	wantMessage string
}

func getExitCodeTests() []exitCodeTest {
	return []exitCodeTest{
		{
			report:       report1,
			wantExitCode: enum.WARNING.Code(),
		},
		{
			report:       report2,
			wantExitCode: enum.WARNING.Code(),
		},
		{
			report:       report3,
			wantExitCode: enum.WARNING.Code(),
		},
		{
			report:       report4,
			wantExitCode: enum.WARNING.Code(),
		},
		{
			report:       report5,
			wantExitCode: enum.OK.Code(),
		},
		{
			report:       report6,
			wantExitCode: enum.CRITICAL.Code(),
		},
	}
}

func getOKMessageTest() []messageTest {
	return []messageTest{
		{
			report:      report5,
			wantMessage: "Nombre de task : 60, Nombre de task centreon : 2",
		},
	}
}

func getErrorMessageTest() []messageTest {
	return []messageTest{
		{
			report:      report1,
			wantMessage: "Test non fini host : hostName1, service : serviceName1",
		},
		{
			report:      report2,
			wantMessage: "Service introuvable host : host1, service : service1, host : host2, service : service2",
		},
		{
			report:      report3,
			wantMessage: "Code non défini 1056, 588",
		},
		{
			report:      report4,
			wantMessage: "Service introuvable host : host1, service : service1, host : host2, service : service2, Test non fini host : hostName1, service : serviceName1, host : hostName2, service : serviceName2, Code non défini 10052, -58",
		},
		{
			report:      report6,
			wantMessage: "Test sans RunId host : hostName1, service : serviceName1",
		},
	}
}

var report1 = &Report{
	TaskNb:         50,
	CentreonTaskNb: 5,
	TasksNotFound:  Tasks{},
	TestsNotDones: TestDatas{
		testData1,
	},
	UnknowErrorCodes: []string{},
}

var report2 = &Report{
	TaskNb:         50,
	CentreonTaskNb: 5,
	TasksNotFound: Tasks{
		{
			Id:   "1",
			Name: "host1-service1",
		},
		{
			Id:   "2",
			Name: "host2-service2",
		},
	},
	TestsNotDones:    TestDatas{},
	UnknowErrorCodes: []string{},
}

var report3 = &Report{
	TaskNb:         50,
	CentreonTaskNb: 5,
	TasksNotFound:  Tasks{},
	TestsNotDones:  TestDatas{},
	UnknowErrorCodes: []string{
		"1056", "588",
	},
}

var report4 = &Report{
	TaskNb:         50,
	CentreonTaskNb: 5,
	TasksNotFound: Tasks{
		{
			Id:   "1",
			Name: "host1-service1",
		},
		{
			Id:   "2",
			Name: "host2-service2",
		},
	},
	TestsNotDones: TestDatas{
		testData1, testData2,
	},
	UnknowErrorCodes: []string{
		"10052", "-58",
	},
}

var report5 = &Report{
	TaskNb:         60,
	CentreonTaskNb: 2,
	TasksNotFound:  Tasks{},
	TestsNotDones:  TestDatas{},
}

var report6 = &Report{
	TaskNb:           60,
	CentreonTaskNb:   2,
	TasksNotFound:    Tasks{},
	TestsNotDones:    TestDatas{},
	TestsWithNoRunId: TestDatas{testData1},
}

var testData1 = TestData{
	HostName:    "hostName1",
	ServiceName: "serviceName1",
}

var testData2 = TestData{
	HostName:    "hostName2",
	ServiceName: "serviceName2",
}
