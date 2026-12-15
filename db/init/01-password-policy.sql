-- Server-side password policy (variant: min length 15, symbol not required).
-- SET PERSIST keeps the values across restarts (stored in mysqld-auto.cnf).
INSTALL COMPONENT 'file://component_validate_password';
SET PERSIST validate_password.policy = 'MEDIUM';
SET PERSIST validate_password.length = 15;
SET PERSIST validate_password.mixed_case_count = 1;
SET PERSIST validate_password.number_count = 1;
SET PERSIST validate_password.special_char_count = 0;
