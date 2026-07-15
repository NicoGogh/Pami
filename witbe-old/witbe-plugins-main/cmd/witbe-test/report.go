package main

import (
	"fmt"
	"os"

	"gitlab.intranet.opt/noc/witbe-plugins/enum"
	"gitlab.intranet.opt/noc/witbe-plugins/format"
)

type Report struct {
	TaskNb           int
	CentreonTaskNb   int
	TasksNotFound    Tasks
	TestsNotDones    TestDatas
	TestsWithNoRunId TestDatas
	UnknowErrorCodes []string
}

func (r *Report) getExitCode() int {
	exitCode := enum.OK.Code()
	if len(r.TasksNotFound) > 0 || len(r.TestsNotDones) > 0 || len(r.UnknowErrorCodes) > 0 {
		exitCode = enum.WARNING.Code()
	}
	if len(r.TestsWithNoRunId) > 0 {
		exitCode = enum.CRITICAL.Code()
	}
	return exitCode
}

func (r *Report) getOKMessage() string {
	return fmt.Sprintf("Nombre de task : %d, Nombre de task centreon : %d", r.TaskNb, r.CentreonTaskNb)
}

func (r *Report) getErrorMessage() string {
	errorMessage := ""
	serviceMessage := ""
	if len(r.TasksNotFound) > 0 {
		errorMessage = format.ConcatMessageWithSeparator(errorMessage, "Service introuvable", ",")
		for _, task := range r.TasksNotFound {
			message := fmt.Sprintf("host : %s, service : %s", task.GetHostName(), task.GetServiceName())
			serviceMessage = format.ConcatMessageWithSeparator(serviceMessage, message, ",")
		}
		errorMessage = format.ConcatMessageWithSeparator(errorMessage, serviceMessage, "")
	}
	testNotDoneMessage := ""
	if len(r.TestsNotDones) > 0 {
		errorMessage = format.ConcatMessageWithSeparator(errorMessage, "Test non fini", ",")
		for _, testNotDone := range r.TestsNotDones {
			message := fmt.Sprintf("host : %s, service : %s", testNotDone.HostName, testNotDone.ServiceName)
			testNotDoneMessage = format.ConcatMessageWithSeparator(testNotDoneMessage, message, ",")
		}
		errorMessage = format.ConcatMessageWithSeparator(errorMessage, testNotDoneMessage, "")
	}
	testWithNoRunIdMessage := ""
	if len(r.TestsWithNoRunId) > 0 {
		errorMessage = format.ConcatMessageWithSeparator(errorMessage, "Test sans RunId", ",")
		for _, testWithNoRunId := range r.TestsWithNoRunId {
			message := fmt.Sprintf("host : %s, service : %s", testWithNoRunId.HostName, testWithNoRunId.ServiceName)
			testWithNoRunIdMessage = format.ConcatMessageWithSeparator(testWithNoRunIdMessage, message, ",")
		}
		errorMessage = format.ConcatMessageWithSeparator(errorMessage, testWithNoRunIdMessage, "")
	}
	unknowCodeMessage := ""
	if len(r.UnknowErrorCodes) > 0 {
		errorMessage = format.ConcatMessageWithSeparator(errorMessage, "Code non défini", ",")
		for _, unknowCode := range r.UnknowErrorCodes {
			message := fmt.Sprint(unknowCode)
			unknowCodeMessage = format.ConcatMessageWithSeparator(unknowCodeMessage, message, ",")
		}
		errorMessage = format.ConcatMessageWithSeparator(errorMessage, unknowCodeMessage, "")
	}

	return errorMessage
}

func (r *Report) SetTestsNotDones(testDatas TestDatas) {
	for _, testData := range testDatas {
		if testData.HasRetry && testData.RunId != "" {
			r.TestsNotDones = append(r.TestsNotDones, testData)
		}
	}
}

func (r *Report) SetTestWithNoRunId(testDatas TestDatas) {
	for _, testData := range testDatas {
		if testData.RunId == "" {
			r.TestsWithNoRunId = append(r.TestsWithNoRunId, testData)
		}
	}
}

func (r *Report) addUnknowErrorCode(unknowErrorCode string) {
	codeAlreadyPresent := false
	for _, code := range r.UnknowErrorCodes {
		if code == unknowErrorCode {
			codeAlreadyPresent = true
			break
		}
	}
	if !codeAlreadyPresent {
		r.UnknowErrorCodes = append(r.UnknowErrorCodes, unknowErrorCode)
	}
}

func (r *Report) PrintReportWithExitCode() {
	exitCode := r.getExitCode()
	message := ""
	if exitCode == enum.OK.Code() {
		message = r.getOKMessage()
	} else {
		message = r.getErrorMessage()
	}
	fmt.Println(format.PluginOutput(enum.CentreonStatus(exitCode), message))
	os.Exit(exitCode)
}
