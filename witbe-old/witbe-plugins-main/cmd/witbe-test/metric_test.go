package main

import (
	"testing"

	"github.com/stretchr/testify/assert"
)

func TestGetStatus(t *testing.T) {
	tests := getStatusTests()

	for _, test := range tests {
		status := test.path.GetStatus()
		assert.Equal(t, status, test.wantStatus, "status should be equal")
	}
}

func TestGetKpis(t *testing.T) {
	tests := getKpisTests()
	for _, test := range tests {
		kpis := test.path.GetKpis(test.metricsToAvoid)

		assert.Equal(t, kpis, test.wantKpis, "Kpis should be equal")
	}
}

func TestGetStatusAndMessage(t *testing.T) {
	tests := getStatusAndMessageTests()
	report := new(Report)
	for _, test := range tests {
		status, message := test.paths.GetStatusAndMessage(report)

		assert.Equal(t, test.wantStatus, status, "status should be equal")
		assert.Equal(t, test.wantMessage, message, "message should be equal")
	}
}

func TestGetAllKpisTests(t *testing.T) {
	tests := getAllKpisTests()
	for _, test := range tests {
		kpis := test.paths.GetKpis(test.metricsToAvoid)
		assert.Equal(t, kpis, test.wantKpis)
	}
}

type statusTest struct {
	path       Path
	wantStatus map[string]StatusDetails
}

type kpisTest struct {
	path           Path
	metricsToAvoid []string
	wantKpis       kpis
}

type statusAndMessageTest struct {
	paths       Paths
	wantMessage string
	wantStatus  int
}

type kpisTests struct {
	paths          Paths
	metricsToAvoid []string
	wantKpis       kpis
}

func getAllKpisTests() []kpisTests {
	return []kpisTests{
		{
			paths: Paths{
				path2, path1,
			},
			metricsToAvoid: []string{},
			wantKpis: kpis{
				"Label2#performance":         80.0,
				"Label2#serviceAvailability": 0,
				"Name1#serviceAvailability":  1,
			},
		},
		{
			paths: Paths{
				path1, path3,
			},
			metricsToAvoid: []string{
				"performance",
			},
			wantKpis: kpis{
				"Label2#serviceAvailability":   0,
				"Name1#serviceAvailability":    1,
				"1-Name1#serviceAvailability":  1,
				"1-Label2#serviceAvailability": 0,
				"Name3#stepPerformance":        1,
			},
		},
	}
}

func getStatusAndMessageTests() []statusAndMessageTest {
	return []statusAndMessageTest{
		{
			paths: Paths{
				path1, path2, path3,
			},
			wantMessage: "Label2(NOK)",
			wantStatus:  1,
		},
		{
			paths: Paths{
				path1,
			},
			wantMessage: "Dernier test effectué OK",
			wantStatus:  0,
		},
		{
			paths: Paths{
				path5,
			},
			wantMessage: "Label2(NOK)",
			wantStatus:  1,
		},
		{
			paths: Paths{
				path6,
			},
			wantMessage: "Label6(NOK)",
			wantStatus:  2,
		},
	}
}

func getStatusTests() []statusTest {
	return []statusTest{
		{
			path:       path1,
			wantStatus: map[string]StatusDetails{},
		},
		{
			path: path2,
			wantStatus: map[string]StatusDetails{
				"Label2": {
					statusCode: 1,
					value:      "NOK",
				},
			},
		},
		{
			path: path3,
			wantStatus: map[string]StatusDetails{
				"Label2": {
					statusCode: 1,
					value:      "NOK",
				},
			},
		},
	}
}

func getKpisTests() []kpisTest {
	return []kpisTest{
		{
			path:           path1,
			metricsToAvoid: []string{},
			wantKpis: kpis{
				"Name1#serviceAvailability": 1,
			},
		},
		{
			path:           path2,
			metricsToAvoid: []string{},
			wantKpis: kpis{
				"Label2#performance":         80.0,
				"Label2#serviceAvailability": 0,
			},
		},
		{
			path: path3,
			metricsToAvoid: []string{
				"stepPerformance",
			},
			wantKpis: map[string]float64{
				"Name3#performance":            80.0,
				"Name1#serviceAvailability":    1,
				"Label2#performance":           80.0,
				"Label2#serviceAvailability":   0,
				"1-Label2#performance":         80.0,
				"1-Label2#serviceAvailability": 0,
			},
		},
	}
}

var path6 = Path{
	Context: "context6",
	Name:    "",
	Out:     "Out6",
	Kpis: map[string]any{
		"sanityCheck": false,
	},
	InputParameters: InputParameters{
		Label: "Label6",
	},
	OutputParameters: OutputParameters{
		Status:     "NOK",
		ReturnCode: 0,
	},
}

var path5 = Path{
	Context: "context5",
	Name:    "",
	Out:     "Out5",
	Kpis: map[string]any{
		"sanityCheck":         false,
		"serviceAvailability": true,
	},
	InputParameters: InputParameters{
		Label: "Label2",
	},
	OutputParameters: OutputParameters{
		Status:     "NOK",
		ReturnCode: 1,
	},
}

var path4 = Path{
	Context: "context4",
	Name:    "",
	Out:     "Out4",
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

var path3 = Path{
	Context: "context3",
	Name:    "Name 3",
	Out:     "Out3",
	Kpis: map[string]any{
		"performance":     80.0,
		"kpistest":        "no working",
		"stepPerformance": true,
	},
	InputParameters: InputParameters{
		Label: "Label3",
	},
	OutputParameters: OutputParameters{
		Kpis: map[string]any{
			"performance":     80.0,
			"kpistest":        "no working",
			"stepPerformance": true,
		},
		Status:     "NOK",
		ReturnCode: 1,
	},
	Path: Paths{
		path1, path2, path4,
	},
}

var path2 = Path{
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

var path1 = Path{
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
