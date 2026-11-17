package synccontract

import (
	"flag"
	"fmt"
	"testing"
)

var contractPath = flag.String(
	"contract",
	"../../tools/testdata/sync-contract/v1.json",
	"path to the versioned sync contract JSON",
)

var reportPath = flag.String(
	"report",
	"../../docs/android/evidence/sync-contract/report.json",
	"path to write the sanitized evidence report",
)

func TestSyncContract(t *testing.T) {
	contract, err := LoadContract(*contractPath)
	if err != nil {
		t.Fatalf("load contract: %v", err)
	}
	report, runErr := RunContract(contract)
	if report == nil {
		t.Fatalf("run contract: %v", runErr)
	}
	if err := WriteReport(*reportPath, report); err != nil {
		t.Fatalf("write report: %v", err)
	}
	if runErr != nil {
		t.Fatalf("run contract: %v", runErr)
	}
	if report.Summary.Result != "passed" {
		t.Fatalf(
			"sync contract failed: %d/%d scenarios, %d/%d steps; see report",
			report.Summary.ScenariosPassed,
			report.Summary.Scenarios,
			report.Summary.StepsPassed,
			report.Summary.Steps,
		)
	}
	t.Log(fmt.Sprintf(
		"sync contract passed: %d/%d scenarios, %d/%d steps; cleanup server=%t db=%t temp=%t",
		report.Summary.ScenariosPassed,
		report.Summary.Scenarios,
		report.Summary.StepsPassed,
		report.Summary.Steps,
		report.Cleanup.ServerClosed,
		report.Cleanup.DatabaseClosed,
		report.Cleanup.TempDirectoryRemoved,
	))
}

func TestRunContractCleansUpAfterFailure(t *testing.T) {
	contract := &Contract{
		SchemaVersion:   1,
		Name:            "cleanup-on-failure",
		ContractVersion: 1,
		APIVersion:      "v1",
		Fixtures:        map[string]any{},
		Scenarios: []Scenario{{
			ID:    "cleanup",
			Title: "失败时仍关闭服务并删除临时数据",
			Steps: []Step{{
				ID: "cleanup.1", Method: "GET", Path: "/health",
				Expect: []Assertion{{Type: "status", Value: 599}},
			}},
		}},
	}
	report, err := RunContract(contract)
	if err != nil {
		t.Fatalf("run contract: %v", err)
	}
	if report.Summary.Result != "failed" || report.Summary.StepsFailed != 1 {
		t.Fatalf("failure summary = %#v", report.Summary)
	}
	if !report.Cleanup.ServerClosed ||
		!report.Cleanup.DatabaseClosed ||
		!report.Cleanup.TempDatabaseRemoved ||
		!report.Cleanup.TempDirectoryRemoved {
		t.Fatalf("failure cleanup = %#v", report.Cleanup)
	}
}
