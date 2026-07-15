package format

import (
	"testing"

	"gitlab.intranet.opt/noc/witbe-plugins/enum"
)

func TestStatusOutput(t *testing.T) {
	status := enum.OK
	message := "test message"

	statusOutput := statusOutput(status, message)

	expectedResult := "OK: test message"
	if statusOutput != expectedResult {
		t.Errorf("status output: got %s, want %s", statusOutput, expectedResult)
	}
}

func TestPluginOutput(t *testing.T) {
	status := enum.OK
	message := "test message"

	pluginOutput := PluginOutput(status, message)

	expectedOutput := "OK: test message"

	if pluginOutput != expectedOutput {
		t.Errorf("plugin output: got %s, want %s", pluginOutput, expectedOutput)
	}
}
