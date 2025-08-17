#!/usr/bin/env python3
"""
Surgical Validation Protocol - Validate modifications before deployment
"""

import ast
import json
import tempfile
import subprocess
import os

class SurgicalValidator:
    def __init__(self):
        self.validation_results = {}
        
    def validate_python_syntax(self, code_content):
        """Validate Python syntax of modified code"""
        try:
            ast.parse(code_content)
            return True, "Syntax valid"
        except SyntaxError as e:
            return False, f"Syntax error: {e}"
    
    def validate_modification_safety(self, original_code, modified_code):
        """Analyze modification safety"""
        safety_report = {
            "safe": True,
            "warnings": [],
            "risks": [],
            "score": 1.0
        }
        
        # Check for dangerous modifications
        dangerous_patterns = [
            "import os.system",
            "eval(",
            "exec(",
            "subprocess.call", 
            "__import__",
            "open(", # File operations
            "socket.", # Network operations
        ]
        
        for pattern in dangerous_patterns:
            if pattern in modified_code and pattern not in original_code:
                safety_report["risks"].append(f"Dangerous pattern added: {pattern}")
                safety_report["safe"] = False
                safety_report["score"] -= 0.3
        
        # Check for essential function preservation
        essential_patterns = ["def do_GET", "def do_POST", "class.*Handler"]
        
        for pattern in essential_patterns:
            if pattern in original_code and pattern not in modified_code:
                safety_report["warnings"].append(f"Essential pattern removed: {pattern}")
                safety_report["score"] -= 0.2
        
        return safety_report
    
    def test_modification_in_isolation(self, modified_code, service_name):
        """Test modified code in isolated environment"""
        test_results = {
            "syntax_valid": False,
            "imports_valid": False,
            "basic_execution": False,
            "isolation_safe": True
        }
        
        # Create temporary file for testing
        with tempfile.NamedTemporaryFile(mode='w', suffix='.py', delete=False) as tmp_file:
            tmp_file.write(modified_code)
            tmp_file_path = tmp_file.name
        
        try:
            # Test syntax
            result = subprocess.run([
                "python3", "-m", "py_compile", tmp_file_path
            ], capture_output=True, text=True)
            
            test_results["syntax_valid"] = result.returncode == 0
            
            if not test_results["syntax_valid"]:
                test_results["syntax_error"] = result.stderr
            
        except Exception as e:
            test_results["isolation_safe"] = False
            test_results["error"] = str(e)
        
        finally:
            # Clean up
            if os.path.exists(tmp_file_path):
                os.unlink(tmp_file_path)
        
        return test_results

def validate_surgical_modification(original_file, modified_file):
    """Complete validation of surgical modification"""
    validator = SurgicalValidator()
    
    # Read files
    with open(original_file, 'r') as f:
        original_code = f.read()
    
    with open(modified_file, 'r') as f:
        modified_code = f.read()
    
    # Validation steps
    syntax_valid, syntax_msg = validator.validate_python_syntax(modified_code)
    safety_report = validator.validate_modification_safety(original_code, modified_code)
    isolation_test = validator.test_modification_in_isolation(modified_code, "test_service")
    
    overall_report = {
        "validation_passed": syntax_valid and safety_report["safe"] and isolation_test["isolation_safe"],
        "syntax_validation": {"valid": syntax_valid, "message": syntax_msg},
        "safety_analysis": safety_report,
        "isolation_test": isolation_test,
        "recommendation": "APPROVED" if syntax_valid and safety_report["safe"] else "REJECTED"
    }
    
    return overall_report

if __name__ == "__main__":
    print("🔍 Surgical Validator ready for deployment validation")
