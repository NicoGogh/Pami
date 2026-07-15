package main

import (
	"testing"

	"gitlab.intranet.opt/noc/witbe-plugins/enum"
)

func TestGetStatusAndMessage(t *testing.T) {
	tests := getStatusAndMessageTest()

	for _, test := range tests {
		status, message := test.robot.GetStatusAndMessage()

		if status != test.wantStatus {
			t.Errorf("for %s (Status): got %d want %d", test.robot.Name, status, test.wantStatus)
		}

		if message != test.wantMessage {
			t.Errorf("for %s (message): got %s want %s", test.robot.Name, message, test.wantMessage)
		}
	}
}

func TestGetPluginOutput(t *testing.T) {
	tests := getOutputTest()

	for _, test := range tests {
		output := test.robots.GetPluginOutput()
		if output != test.wantOutput {
			t.Errorf("for %s, got %s want %s", test.testName, output, test.wantOutput)
		}
	}
}

type statusAndMessageTest struct {
	robot       Robot
	wantStatus  int
	wantMessage string
}

type outputTest struct {
	robots     Robots
	testName   string
	wantOutput string
}

var skinTag = "skinTag"
var description = "description"
var robotType = "roboptType"
var cityId = 5
var verified = true
var minionName = "minionName"
var skin = "skin"

var robotsOK Robots = Robots{
	{
		Id:          "1",
		Name:        "test ok 1",
		SkinTag:     &skinTag,
		Description: &description,
		RobotType:   &robotType,
		CityID:      &cityId,
		Verified:    &verified,
		MinionName:  &minionName,
		Skin:        &skin,
		Status: map[string]StatusDetail{
			"connection": {
				Id:   "1",
				Name: "Available",
			},
			"license": {
				Id:   "2",
				Name: "Valid license",
			},
			"operational_status": {
				Id:   "3",
				Name: "Active",
			},
			"software": {
				Id:   "4",
				Name: "Up to date",
			},
		},
	},
	{
		Id:          "2",
		Name:        "test ok 2",
		SkinTag:     &skinTag,
		Description: &description,
		RobotType:   &robotType,
		CityID:      &cityId,
		Verified:    &verified,
		MinionName:  &minionName,
		Skin:        &skin,
		Status: map[string]StatusDetail{
			"connection": {
				Id:   "1",
				Name: "Available",
			},
			"license": {
				Id:   "2",
				Name: "Valid license",
			},
			"operational_status": {
				Id:   "3",
				Name: "Active",
			},
			"software": {
				Id:   "4",
				Name: "Up to date",
			},
		},
	},
}

var robotsWarning Robots = Robots{
	{
		Id:          "1",
		Name:        "test warning 1",
		SkinTag:     &skinTag,
		Description: &description,
		RobotType:   &robotType,
		CityID:      &cityId,
		Verified:    &verified,
		MinionName:  &minionName,
		Skin:        &skin,
		Status: map[string]StatusDetail{
			"connection": {
				Id:   "1",
				Name: "Available",
			},
			"license": {
				Id:   "2",
				Name: "Valid license",
			},
			"operational_status": {
				Id:   "3",
				Name: "Active",
			},
			"software": {
				Id:   "4",
				Name: "Not up to date",
			},
			"health": {
				Id:   "5",
				Name: "OK",
			},
		},
	},
	{
		Id:          "2",
		Name:        "test warning 2",
		SkinTag:     &skinTag,
		Description: &description,
		RobotType:   &robotType,
		CityID:      &cityId,
		Verified:    &verified,
		MinionName:  &minionName,
		Skin:        &skin,
		Status: map[string]StatusDetail{
			"connection": {
				Id:   "1",
				Name: "Available",
			},
			"license": {
				Id:   "2",
				Name: "Valid license",
			},
			"operational_status": {
				Id:   "3",
				Name: "Active",
			},
			"software": {
				Id:   "4",
				Name: "Not valid",
			},
		},
	},
}

var robotsCritical Robots = Robots{
	{
		Id:          "1",
		Name:        "test critical 1",
		SkinTag:     &skinTag,
		Description: &description,
		RobotType:   &robotType,
		CityID:      &cityId,
		Verified:    &verified,
		MinionName:  &minionName,
		Skin:        &skin,
		Status: map[string]StatusDetail{
			"connection": {
				Id:   "1",
				Name: "Not Available",
			},
			"license": {
				Id:   "2",
				Name: "Valid license",
			},
			"operational_status": {
				Id:   "3",
				Name: "Not Active",
			},
			"software": {
				Id:   "4",
				Name: "Up to date",
			},
		},
	},
	{
		Id:          "2",
		Name:        "test critical 2",
		SkinTag:     &skinTag,
		Description: &description,
		RobotType:   &robotType,
		CityID:      &cityId,
		Verified:    &verified,
		MinionName:  &minionName,
		Skin:        &skin,
		Status: map[string]StatusDetail{
			"connection": {
				Id:   "1",
				Name: "Available",
			},
			"license": {
				Id:   "2",
				Name: "Invalid license",
			},
			"operational_status": {
				Id:   "3",
				Name: "Active",
			},
			"software": {
				Id:   "4",
				Name: "Not valid",
			},
		},
	},
}

var combinedRobots = append(append(robotsOK, robotsCritical...), robotsWarning...)

func getStatusAndMessageTest() []statusAndMessageTest {
	tests := []statusAndMessageTest{
		{
			robot:       robotsOK[0],
			wantStatus:  enum.OK.Code(),
			wantMessage: "",
		},
		{
			robot:       robotsCritical[0],
			wantStatus:  enum.CRITICAL.Code(),
			wantMessage: "test critical 1(connection=Not Available,operationalStatus=Not Active)",
		},
		{
			robot:       robotsCritical[1],
			wantStatus:  enum.CRITICAL.Code(),
			wantMessage: "test critical 2(license=Invalid license,software=Not valid)",
		},
		{
			robot:       robotsWarning[0],
			wantStatus:  enum.WARNING.Code(),
			wantMessage: "test warning 1(software=Not up to date)",
		},
		{
			robot:       robotsWarning[1],
			wantStatus:  enum.WARNING.Code(),
			wantMessage: "test warning 2(software=Not valid)",
		},
	}
	return tests
}

func getOutputTest() []outputTest {
	tests := []outputTest{
		{
			robots:     robotsOK,
			testName:   "robot ok",
			wantOutput: "OK: Tout les robots sont OK",
		},
		{
			robots:     robotsWarning,
			testName:   "robot warning",
			wantOutput: "WARNING: test warning 1(software=Not up to date), test warning 2(software=Not valid)",
		},
		{
			robots:     robotsCritical,
			testName:   "robot critical",
			wantOutput: "CRITICAL: test critical 1(connection=Not Available,operationalStatus=Not Active), test critical 2(license=Invalid license,software=Not valid)",
		},
		{
			robots:     Robots{},
			testName:   "robot empty",
			wantOutput: "CRITICAL: Aucun robots Witbe",
		},
		{
			robots:     combinedRobots,
			testName:   "robot empty",
			wantOutput: "CRITICAL: test critical 1(connection=Not Available,operationalStatus=Not Active), test critical 2(license=Invalid license,software=Not valid), test warning 1(software=Not up to date), test warning 2(software=Not valid)",
		},
	}
	return tests
}
