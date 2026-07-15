package main

import (
	"testing"

	"github.com/stretchr/testify/assert"
)

func TestGetHostId(t *testing.T) {
	tests := getHostTest()

	for _, test := range tests {
		id, err := test.hosts.GetHostId(test.hostname)

		assert.Equal(t, id, test.wantId, "id should be equal")

		if test.wantError {
			assert.NotNil(t, err, "error should be not nil")
		}
		if !test.wantError {
			assert.Nil(t, err, "error should be nil")
		}
	}
}

func TestGetServiceId(t *testing.T) {
	tests := getServiceTest()

	for _, test := range tests {
		id, err := test.hosts.GetServiceId(test.hostname, test.serviceName)

		assert.Equal(t, id, test.wantId, "id should be equal")

		if test.wantError {
			assert.NotNil(t, err, "error should be not nil")
		}
		if !test.wantError {
			assert.Nil(t, err, "error should be nil")
		}
	}
}

func getHostTest() []testGetHostId {
	tests := []testGetHostId{
		{
			hosts: Hosts{
				host_1, host_2,
			},
			hostname:  "hostName1",
			wantId:    1,
			wantError: false,
		},
		{
			hosts: Hosts{
				host_1, host_2,
			},
			hostname:  "hostAlias2",
			wantId:    2,
			wantError: false,
		},
		{
			hosts: Hosts{
				host_1, host_2,
			},
			hostname:  "hostAlias4",
			wantId:    0,
			wantError: true,
		},
	}
	return tests
}

func getServiceTest() []testGetServiceId {
	tests := []testGetServiceId{
		{
			hosts: Hosts{
				host_1, host_2,
			},
			hostname:    "hostName1",
			serviceName: "service2",
			wantId:      2,
			wantError:   false,
		},
		{
			hosts: Hosts{
				host_1, host_2,
			},
			hostname:    "hostAlias2",
			serviceName: "service1",
			wantId:      1,
			wantError:   false,
		},
		{
			hosts: Hosts{
				host_1, host_2,
			},
			hostname:    "hostAlias1",
			serviceName: "service_not_found",
			wantId:      0,
			wantError:   true,
		},
		{
			hosts: Hosts{
				host_1, host_2,
			},
			hostname:    "hostAlias4",
			serviceName: "service1",
			wantId:      0,
			wantError:   true,
		},
	}
	return tests
}

type testGetHostId struct {
	hosts     Hosts
	hostname  string
	wantId    int
	wantError bool
}

type testGetServiceId struct {
	hosts       Hosts
	hostname    string
	serviceName string
	wantId      int
	wantError   bool
}

var host_1 = Host{
	Id:          1,
	Alias:       "hostAlias1",
	DisplayName: "hostName1",
	Services: Services{
		service_1, service_2,
	},
}

var host_2 = Host{
	Id:          2,
	Alias:       "hostAlias2",
	DisplayName: "hostName2",
	Services: Services{
		service_1, service_2,
	},
}

var service_1 = Service{
	Id:          1,
	Description: "service1 description",
	DisplayName: "service1",
	State:       1,
}

var service_2 = Service{
	Id:          2,
	Description: "service2 description",
	DisplayName: "service2",
	State:       2,
}
