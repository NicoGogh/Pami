package main

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/mock"
)

type mockCentreonClient struct {
	mock.Mock
}

func newMockCentreonClient() *mockCentreonClient {
	return &mockCentreonClient{}
}

func (mcc *mockCentreonClient) GetHostsByHostName(hostname string) Hosts {
	args := mcc.Called(hostname)
	return args.Get(0).(Hosts)
}

func (mcc *mockCentreonClient) PostRessources(ressource RessourceBody) {

}

func TestGetTaskValidFormat(t *testing.T) {
	tests := getTaskValidFormatTest()

	for _, test := range tests {
		tasksResult := test.tasks.GetValidFormatTasks()
		assert.Equal(t, tasksResult, test.wantTasks, "Tasks should be equal")
	}
}

func TestGetCentreonTask(t *testing.T) {
	tests := getCentreonTaskTest()
	m := newMockCentreonClient()
	for _, test := range tests {
		m.On("GetHostsByHostName", mock.AnythingOfType("string")).Return(test.mockCentreonHost)
		report := new(Report)
		centreonTestDatas := test.tasks.GetCentreonTestDatas(m, report)

		assert.Equal(t, centreonTestDatas, test.wantTestDatas, "TestDatas should be equal")
		assert.Equal(t, report, test.wantReport, "Report should be equal")
	}
}

func getTaskValidFormatTest() []testValidFormatTasks {
	tests := []testValidFormatTasks{
		{
			tasks: Tasks{
				task1, task2, task3,
			},
			wantTasks: Tasks{
				task1,
			},
		},
	}
	return tests
}

func getCentreonTaskTest() []testGetCentreonTask {
	tests := []testGetCentreonTask{
		{
			tasks: Tasks{
				task1, task2, task3,
			},
			mockCentreonHost: Hosts{
				host1, host2,
			},
			wantReport: new(Report),
			wantTestDatas: TestDatas{
				TestData{
					ScenarioId:  "1",
					HostId:      1,
					HostName:    "host1",
					ServiceId:   1,
					ServiceName: "service1",
				},
			},
		},
		{
			tasks: Tasks{
				task4, task5, task6,
			},
			mockCentreonHost: Hosts{
				host1, host2,
			},
			wantReport: &Report{
				TasksNotFound: Tasks{
					{
						Id:   "6",
						Name: "host1-service6",
					},
				},
			},
			wantTestDatas: TestDatas{
				{
					ScenarioId:  "4",
					HostId:      2,
					HostName:    "host2",
					ServiceId:   2,
					ServiceName: "service2",
				},
			},
		},
	}
	return tests
}

type testValidFormatTasks struct {
	tasks     Tasks
	wantTasks Tasks
}

type testGetCentreonTask struct {
	tasks            Tasks
	mockCentreonHost Hosts
	wantReport       *Report
	wantTestDatas    TestDatas
}

var task1 = Task{
	Id:   "1",
	Name: "host1-service1",
}

var task2 = Task{
	Id:   "2",
	Name: "DEV-service1",
}

var task3 = Task{
	Id:   "3",
	Name: "task3",
}

var task4 = Task{
	Id:   "4",
	Name: "host2-service2",
}

var task5 = Task{
	Id:   "5",
	Name: "host5-service2",
}

var task6 = Task{
	Id:   "6",
	Name: "host1-service6",
}

var host1 = Host{
	Id:          1,
	Alias:       "host1",
	DisplayName: "host1",
	Services: Services{
		service1, service2,
	},
}

var host2 = Host{
	Id:          2,
	Alias:       "host2",
	DisplayName: "host2",
	Services: Services{
		service1, service2,
	},
}

var service1 = Service{
	Id:          1,
	Description: "description service 1",
	DisplayName: "service1",
	State:       0,
}

var service2 = Service{
	Id:          2,
	Description: "description service 2",
	DisplayName: "service2",
	State:       1,
}
