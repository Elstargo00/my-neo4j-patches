# Makefile for Neo4j Switcher Testing
# ===================================

.PHONY: help setup test test-verbose test-current test-list test-help test-invalid clean lint check-script

# Test configuration
TEST_DIR := test_env
MOCK_CONF := $(TEST_DIR)/neo4j.conf
MOCK_DATA := $(TEST_DIR)/data/databases
SCRIPT := ./neo4j-switcher.sh

# Default target
help:
	@echo "Neo4j Switcher Test Suite"
	@echo "========================="
	@echo ""
	@echo "Setup:"
	@echo "  setup         Create mock Neo4j environment for testing"
	@echo "  clean         Remove test environment and temporary files"
	@echo ""
	@echo "Testing:"
	@echo "  test          Run all tests"
	@echo "  test-verbose  Run tests with detailed output"
	@echo "  test-current  Test current database function"
	@echo "  test-list     Test list databases function"
	@echo "  test-help     Test help/usage display"
	@echo "  test-invalid  Test invalid command handling"
	@echo ""
	@echo "Code Quality:"
	@echo "  lint          Check script syntax"
	@echo "  check-script  Verify script permissions and syntax"

# Setup mock Neo4j environment
setup:
	@echo "Creating mock Neo4j environment..."
	@mkdir -p $(MOCK_DATA)/neo4j
	@mkdir -p $(MOCK_DATA)/testdb1
	@mkdir -p $(MOCK_DATA)/testdb2
	@mkdir -p $(MOCK_DATA)/emptydb
	@echo "# Mock Neo4j Configuration" > $(MOCK_CONF)
	@echo "initial.dbms.default_database=testdb1" >> $(MOCK_CONF)
	@echo "# Other config options..." >> $(MOCK_CONF)
	@touch $(MOCK_DATA)/neo4j/store_lock
	@touch $(MOCK_DATA)/testdb1/store_lock
	@touch $(MOCK_DATA)/testdb2/store_lock
	@echo "Mock environment created in $(TEST_DIR)/"

# Create test script that uses mock environment
create-test-wrapper:
	@echo "#!/bin/bash" > test_wrapper.sh
	@echo "# Test wrapper for neo4j-switcher.sh" >> test_wrapper.sh
	@echo "export NEO4J_CONF='$(MOCK_CONF)'" >> test_wrapper.sh
	@echo "export NEO4J_DATA='$(MOCK_DATA)'" >> test_wrapper.sh
	@echo 'exec ./neo4j-switcher.sh "$$@"' >> test_wrapper.sh
	@chmod +x test_wrapper.sh

# Test current database function
test-current: setup create-test-wrapper
	@echo "Testing current database function..."
	@echo "Expected: testdb1"
	@echo "Actual output:"
	@./test_wrapper.sh current
	@echo ""

# Test list databases function
test-list: setup create-test-wrapper
	@echo "Testing list databases function..."
	@echo "Expected: Should show neo4j, testdb1 (active), testdb2, emptydb"
	@echo "Actual output:"
	@./test_wrapper.sh list
	@echo ""

# Test help display
test-help: create-test-wrapper
	@echo "Testing help/usage display..."
	@echo "Testing with no arguments:"
	@./test_wrapper.sh
	@echo ""
	@echo "Testing with invalid argument:"
	@./test_wrapper.sh --help
	@echo ""

# Test invalid command handling
test-invalid: create-test-wrapper
	@echo "Testing invalid command handling..."
	@echo "Testing with 'switch' command (not implemented):"
	@./test_wrapper.sh switch testdb2
	@echo ""

# Test with different config scenarios
test-scenarios: setup
	@echo "Testing different configuration scenarios..."
	
	@echo "Scenario 1: No default database configured"
	@echo "# Mock Neo4j Configuration" > $(MOCK_CONF)
	@echo "# No default database set" >> $(MOCK_CONF)
	@echo "Expected: Should default to 'neo4j'"
	@./test_wrapper.sh current
	@echo ""
	
	@echo "Scenario 2: Empty data directory"
	@rm -rf $(MOCK_DATA)/*
	@mkdir -p $(MOCK_DATA)
	@echo "Expected: Should handle empty directory gracefully"
	@./test_wrapper.sh list
	@echo ""
	
	@echo "Scenario 3: Non-existent config file"
	@rm -f $(MOCK_CONF)
	@echo "Expected: Should handle missing config file"
	@./test_wrapper.sh current
	@echo ""

# Run all tests
test: test-current test-list test-help test-invalid test-scenarios
	@echo "All tests completed!"

# Run tests with verbose output and timing
test-verbose: setup create-test-wrapper
	@echo "Running verbose test suite..."
	@echo "=========================================="
	@echo ""
	
	@echo "1. Script permissions check:"
	@ls -la $(SCRIPT)
	@echo ""
	
	@echo "2. Mock environment structure:"
	@find $(TEST_DIR) -type f -exec ls -la {} \;
	@echo ""
	
	@echo "3. Configuration file content:"
	@cat $(MOCK_CONF) 2>/dev/null || echo "Config file not found"
	@echo ""
	
	@echo "4. Testing current database (verbose):"
	@bash -x ./test_wrapper.sh current
	@echo ""
	
	@echo "5. Testing list databases (verbose):"
	@bash -x ./test_wrapper.sh list
	@echo ""

# Code quality checks
lint:
	@echo "Checking script syntax..."
	@bash -n $(SCRIPT) && echo "Syntax check passed!" || echo "Syntax errors found!"

check-script:
	@echo "Verifying script setup..."
	@test -f $(SCRIPT) && echo "✓ Script exists" || echo "✗ Script not found"
	@test -x $(SCRIPT) && echo "✓ Script is executable" || echo "✗ Script not executable"
	@bash -n $(SCRIPT) && echo "✓ Script syntax valid" || echo "✗ Script has syntax errors"

# Performance test
test-performance: setup create-test-wrapper
	@echo "Running performance tests..."
	@echo "Testing response time for 'current' command:"
	@time ./test_wrapper.sh current > /dev/null
	@echo ""
	@echo "Testing response time for 'list' command:"
	@time ./test_wrapper.sh list > /dev/null
	@echo ""

# Integration test with edge cases
test-edge-cases: setup create-test-wrapper
	@echo "Testing edge cases..."
	
	@echo "Edge case 1: Database name with special characters"
	@mkdir -p $(MOCK_DATA)/test-db-with-hyphens
	@mkdir -p $(MOCK_DATA)/test_db_with_underscores
	@./test_wrapper.sh list
	@echo ""
	
	@echo "Edge case 2: Very long database name"
	@mkdir -p $(MOCK_DATA)/very_long_database_name_that_might_cause_issues_with_display
	@./test_wrapper.sh list
	@echo ""

# Clean up test environment
clean:
	@echo "Cleaning up test environment..."
	@rm -rf $(TEST_DIR)/
	@rm -f test_wrapper.sh
	@echo "Test environment cleaned!"

# Complete test suite with cleanup
test-all: clean setup test test-edge-cases test-performance clean
	@echo "Complete test suite finished!"