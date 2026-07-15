package main

import (
	"fmt"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/mock"
)

type mockWitbeClient struct {
	mock.Mock
}

func newMockWitbeClient() *mockWitbeClient {
	return &mockWitbeClient{}
}

func (mwc *mockWitbeClient) GetTasks() Tasks {
	args := mwc.Called()
	return args.Get(0).(Tasks)
}

func (mwc *mockWitbeClient) GetTaskInstances(scenarioId string) Instances {
	args := mwc.Called(scenarioId)
	return args.Get(0).(Instances)
}

func (mwc *mockWitbeClient) GetTaskResults(runId string) (Paths, error) {
	args := mwc.Called(runId)
	return args.Get(0).(Paths), args.Error(1)
}

func TestGetWitbeDataTests(t *testing.T) {
	tests := getWitbeDataTests()
	m := newMockWitbeClient()
	for _, test := range tests {
		m.ExpectedCalls = nil
		report := new(Report)
		m.On("GetTaskInstances", mock.AnythingOfType("string")).Return(test.mockInstances)
		if len(test.mockPathsFirst) == 0 {
			m.On("GetTaskResults", mock.AnythingOfType("string")).Return(test.mockPathsFirst, fmt.Errorf("")).Once()
		} else {
			m.On("GetTaskResults", mock.AnythingOfType("string")).Return(test.mockPathsFirst, nil).Once()
		}

		if len(test.mockPaths) == 0 {
			m.On("GetTaskResults", mock.AnythingOfType("string")).Return(test.mockPaths, fmt.Errorf(""))
		} else {
			m.On("GetTaskResults", mock.AnythingOfType("string")).Return(test.mockPaths, nil)
		}
		test.testDatas.SetWitbeData(m, test.metricsToAVoid, test.hasNoMetrics, report, 20*time.Second, 2*time.Second)
		assert.Equal(t, test.wantTestDatas, test.testDatas, "testData should be equal")
		assert.Equal(t, test.wantReport, report, "report should be equal")
	}
}

func getWitbeDataTests() []witbeDataTest {
	return []witbeDataTest{
		{
			testDatas: TestDatas{
				testData,
			},
			wantTestDatas: TestDatas{
				TestData{
					ScenarioId:  "1",
					HostName:    "test",
					HostId:      1,
					ServiceName: "test",
					ServiceId:   1,
					RunId:       "2",
					StatusCode:  1,
					Message:     "Label2(NOK)",
					Metrics:     "'Label2#performance'=80;;;; 'Label2#serviceAvailability'=0;;;; 'Name1#serviceAvailability'=1;;;;",
					HasRetry:    false,
				},
			},
			metricsToAVoid: []string{},
			hasNoMetrics:   false,
			mockInstances: Instances{
				mockInstance1,
			},
			mockPathsFirst: Paths{},
			mockPaths: Paths{
				mockPath1, mockPath2,
			},
			wantReport: &Report{},
		},
		{
			testDatas: TestDatas{
				testData,
			},
			wantTestDatas: TestDatas{
				TestData{
					ScenarioId:  "1",
					HostName:    "test",
					HostId:      1,
					ServiceName: "test",
					ServiceId:   1,
					RunId:       "2",
					StatusCode:  0,
					Message:     "",
					HasRetry:    true,
				},
			},
			metricsToAVoid: []string{},
			hasNoMetrics:   false,
			mockInstances: Instances{
				mockInstance1,
			},
			mockPathsFirst: Paths{},
			mockPaths:      Paths{},
			wantReport: &Report{
				TestsNotDones: TestDatas{
					{
						ScenarioId:  "1",
						HostName:    "test",
						HostId:      1,
						ServiceName: "test",
						ServiceId:   1,
						RunId:       "2",
						StatusCode:  0,
						Message:     "",
						HasRetry:    true,
					},
				},
			},
		},
		{
			testDatas: TestDatas{
				testData,
			},
			wantTestDatas: TestDatas{
				TestData{
					ScenarioId:  "1",
					HostName:    "test",
					HostId:      1,
					ServiceName: "test",
					ServiceId:   1,
					RunId:       "",
					StatusCode:  0,
					Message:     "",
					HasRetry:    true,
				},
			},
			metricsToAVoid: []string{},
			hasNoMetrics:   false,
			mockInstances:  Instances{},
			mockPathsFirst: Paths{},
			mockPaths:      Paths{},
			wantReport: &Report{
				TestsWithNoRunId: TestDatas{
					{
						ScenarioId:  "1",
						HostName:    "test",
						HostId:      1,
						ServiceName: "test",
						ServiceId:   1,
						RunId:       "",
						StatusCode:  0,
						Message:     "",
						HasRetry:    true,
					},
				},
			},
		},
	}
}

type witbeDataTest struct {
	testDatas      TestDatas
	wantTestDatas  TestDatas
	metricsToAVoid []string
	hasNoMetrics   bool
	mockInstances  Instances
	mockPathsFirst Paths
	mockPaths      Paths
	wantReport     *Report
}

var testData = TestData{
	ScenarioId:  "1",
	HostName:    "test",
	HostId:      1,
	ServiceName: "test",
	ServiceId:   1,
}

var mockInstance1 = Instance{
	Id: "2",
	RunInfos: RunInfos{
		LastRunUuid: "2",
		LastRunDate: "2024-11-09T08:20:44",
	},
}

var mockPath1 = Path{
	Context: "context1",
	Name:    "Name 1",
	Out:     "Out1",
	Kpis: map[string]any{
		"serviceAvailability": true,
	},
	InputParameters: InputParameters{
		Label: "Label1",
	},
	OutputParameters: OutputParameters{
		Kpis: map[string]any{
			"serviceAvailability": true,
		},
		Status:     "OK",
		ReturnCode: 0,
	},
}

var mockPath2 = Path{
	Context: "context2",
	Name:    "",
	Out:     "Out2",
	Kpis: map[string]any{
		"performance":         80.0,
		"serviceAvailability": false,
	},
	InputParameters: InputParameters{
		Label: "Label2",
	},
	OutputParameters: OutputParameters{
		Kpis: map[string]any{
			"performance":         80.0,
			"serviceAvailability": false,
		},
		Status:     "NOK",
		ReturnCode: 1,
	},
}
