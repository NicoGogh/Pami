package main

import (
	"testing"

	"gitlab.intranet.opt/noc/witbe-plugins/enum"
)

func TestGetStatusAndMessage(t *testing.T) {
	tests := getStatusAndMessageTest()

	for _, test := range tests {
		status, message := test.device.GetStatusAndMessage()
		if status != test.wantStatus {
			t.Errorf("for %s (Status): got %d want %d", test.device.Name, status, test.wantStatus)
		}
		if message != test.wantMessage {
			t.Errorf("for %s (message): got %s want %s", test.device.Name, message, test.wantMessage)
		}
	}
}

func TestGetPluginOutput(t *testing.T) {
	tests := getOutputTest()

	for _, test := range tests {
		output := test.devices.GetPluginOutput()
		if output != test.wantOutput {
			t.Errorf("for %s, got %s want %s", test.testName, output, test.wantOutput)
		}
	}
}

type statusAndMessageTest struct {
	device      Device
	wantStatus  int
	wantMessage string
}

type outputTest struct {
	devices    Devices
	testName   string
	wantOutput string
}

var devicesOk = Devices{
	{
		Id:     "1",
		Name:   "test ok 1",
		Uuid:   "123",
		Locked: false,
		Status: DeviceStatus{
			OperationalStatus: StatusDetails{
				Id:   "1",
				Name: "Active",
			},
		},
	},
}

var devicesWarning = Devices{
	{
		Id:     "1",
		Name:   "test warning 1",
		Uuid:   "123",
		Locked: true,
		Status: DeviceStatus{
			OperationalStatus: StatusDetails{
				Id:   "1",
				Name: "Active",
			},
		},
	},
	{
		Id:     "2",
		Name:   "test warning 2",
		Uuid:   "123",
		Locked: true,
		Status: DeviceStatus{
			OperationalStatus: StatusDetails{
				Id:   "1",
				Name: "Active",
			},
		},
	},
}

var devicesCritical = Devices{
	{
		Id:     "1",
		Name:   "test critical 1",
		Uuid:   "123",
		Locked: false,
		Status: DeviceStatus{
			OperationalStatus: StatusDetails{
				Id:   "1",
				Name: "Not Active",
			},
		},
	},
	{
		Id:     "1",
		Name:   "test critical 2",
		Uuid:   "123",
		Locked: true,
		Status: DeviceStatus{
			OperationalStatus: StatusDetails{
				Id:   "1",
				Name: "Inactive",
			},
		},
	},
}

var combinedDevices = append(append(devicesOk, devicesCritical...), devicesWarning...)

func getStatusAndMessageTest() []statusAndMessageTest {
	tests := []statusAndMessageTest{
		{
			device:      devicesOk[0],
			wantStatus:  enum.OK.Code(),
			wantMessage: "",
		},
		{
			device:      devicesCritical[0],
			wantStatus:  enum.CRITICAL.Code(),
			wantMessage: "test critical 1(operationalStatus=Not Active)",
		},
		{
			device:      devicesCritical[1],
			wantStatus:  enum.CRITICAL.Code(),
			wantMessage: "test critical 2(operationalStatus=Inactive,Locked=true)",
		},
		{
			device:      devicesWarning[0],
			wantStatus:  enum.WARNING.Code(),
			wantMessage: "test warning 1(Locked=true)",
		},
	}
	return tests
}

func getOutputTest() []outputTest {
	tests := []outputTest{
		{
			devices:    devicesOk,
			testName:   "device ok",
			wantOutput: "OK: Tout les devices sont OK",
		},
		{
			devices:    devicesWarning,
			testName:   "device warning",
			wantOutput: "WARNING: test warning 1(Locked=true), test warning 2(Locked=true)",
		},
		{
			devices:    devicesCritical,
			testName:   "device critical",
			wantOutput: "CRITICAL: test critical 1(operationalStatus=Not Active), test critical 2(operationalStatus=Inactive,Locked=true)",
		},
		{
			devices:    Devices{},
			testName:   "device empty",
			wantOutput: "CRITICAL: Aucun device Witbe",
		},
		{
			devices:    combinedDevices,
			testName:   "device combined",
			wantOutput: "CRITICAL: test critical 1(operationalStatus=Not Active), test critical 2(operationalStatus=Inactive,Locked=true), test warning 1(Locked=true), test warning 2(Locked=true)",
		},
	}
	return tests
}
