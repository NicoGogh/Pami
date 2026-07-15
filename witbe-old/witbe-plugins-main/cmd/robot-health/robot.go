package main

import (
	"fmt"

	"gitlab.intranet.opt/noc/witbe-plugins/enum"
	"gitlab.intranet.opt/noc/witbe-plugins/format"
)

type WitbeRobotResponse struct {
	Robots Robots
}

type Robots []Robot

func (robots Robots) GetPluginOutput() string {
	status, message := robots.GetStatusAndMessage()

	return format.PluginOutput(enum.CentreonStatus(status), message)
}

func (robots Robots) GetStatusAndMessage() (int, string) {
	robotsStatus := enum.OK.Code()
	robotsMessage := ""

	for _, robot := range robots {
		robotStatus, robotMessage := robot.GetStatusAndMessage()
		if robotStatus > robotsStatus {
			robotsStatus = robotStatus
		}

		if robotMessage != "" {
			if robotsMessage != "" {
				robotsMessage = fmt.Sprintf("%s, %s", robotsMessage, robotMessage)
			} else {
				robotsMessage = robotMessage
			}
		}
	}

	if robotsStatus == 0 {
		robotsMessage = "Tout les robots sont OK"
	}

	if len(robots) == 0 {
		robotsStatus = enum.CRITICAL.Code()
		robotsMessage = "Aucun robots Witbe"
	}

	return robotsStatus, robotsMessage
}

type Robot struct {
	Id          string                  `json:"id"`
	Name        string                  `json:"name"`
	SkinTag     *string                 `json:"skin_tag"`
	Description *string                 `json:"description"`
	RobotType   *string                 `json:"robot_type"`
	CityID      *int                    `json:"city_id"`
	Verified    *bool                   `json:"verified"`
	MinionName  *string                 `json:"minion_name"`
	Skin        *string                 `json:"skin"`
	Status      map[string]StatusDetail `json:"status"`
}

func (robot Robot) GetStatusAndMessage() (int, string) {
	status := enum.OK.Code()
	message := ""

	if robot.Status["connection"].Name != "Available" {
		status = enum.CRITICAL.Code()
		message = fmt.Sprintf("%sconnection=%s,", message, robot.Status["connection"].Name)
	}

	if robot.Status["license"].Name != "Valid license" {
		status = enum.CRITICAL.Code()
		message = fmt.Sprintf("%slicense=%s,", message, robot.Status["license"].Name)
	}

	if robot.Status["operational_status"].Name != "Active" {
		status = enum.CRITICAL.Code()
		message = fmt.Sprintf("%soperationalStatus=%s,", message, robot.Status["operational_status"].Name)
	}

	if robot.Status["software"].Name != "Up to date" {
		if status < enum.WARNING.Code() {
			status = enum.WARNING.Code()
		}
		message = fmt.Sprintf("%ssoftware=%s,", message, robot.Status["software"].Name)
	}

	if status == enum.OK.Code() {
		return status, ""
	} else {
		message = fmt.Sprintf("%s(%s)", robot.Name, message)
		format.ReplaceLastOccurence(&message, ",", "")
		return status, message
	}
}

type StatusDetail struct {
	Id   string `json:"id"`
	Name string `json:"name"`
}
