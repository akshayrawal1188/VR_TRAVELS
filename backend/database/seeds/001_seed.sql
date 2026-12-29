-- =============================================================================
-- VR Travels — Initial Seed Data
-- Exact 19 Pickup Stops (A–S) and Trips 1 & 2 for VR Travels Admission Form
-- =============================================================================

SET NAMES utf8mb4;

-- 1. Default Admin Account (Phone: 9999999999 | Password: Admin@1234)
--    CHANGE IMMEDIATELY on first login (must_change_password = 1)!
INSERT IGNORE INTO users (role, phone, password_hash, display_name, is_active, must_change_password)
VALUES (
    'ADMIN',
    '9999999999',
    '$2y$10$V7k/QXsx.rbHzE5t7RokJunWe2tA.ZQVF.TGDe2qS2iXGGCAgyaOW',
    'VR Travels Admin',
    1,
    1
);

-- 2. Default Expense Categories
INSERT IGNORE INTO expense_categories (code, name, is_active) VALUES
    ('FUEL', 'Fuel', 1),
    ('SALARY', 'Staff Salary', 1),
    ('MAINTENANCE', 'Maintenance & Repairs', 1),
    ('INSURANCE', 'Insurance', 1),
    ('TOLL_PARKING', 'Toll & Parking', 1),
    ('PERMIT_TAX', 'Permit & Tax', 1),
    ('OFFICE_MISC', 'Office & Miscellaneous', 1);

-- 3. Default Route (R1) matching Google Form stops A–S
INSERT IGNORE INTO routes (route_code, route_name, start_point, end_point, is_active)
VALUES ('R1', 'Main College Route (A–S)', 'A. RAGINI', 'College Campus', 1);

SET @r1_id = (SELECT id FROM routes WHERE route_code = 'R1' LIMIT 1);

-- 4. Exact 19 Pickup Stops from Google Form PICK UP (STOP)
--    Note: form_option_label preserves EXACT spelling from Google Form
--    (including 'J. CANDDEL WOOD' and 'N. TULSI SOCEITY') for reliable webhook matching.
INSERT IGNORE INTO route_stops (route_id, stop_code, form_option_label, display_name, stop_order, default_monthly_fee, is_active) VALUES
    (@r1_id, 'A', 'A. RAGINI',                'Ragini',                 1, 1500.00, 1),
    (@r1_id, 'B', 'B. APPLE PLAZA',           'Apple Plaza',            2, 1500.00, 1),
    (@r1_id, 'C', 'C. AMBE GREEN (SAYONA)',   'Ambe Green (Sayona)',    3, 1500.00, 1),
    (@r1_id, 'D', 'D. MEERA MADHAV',          'Meera Madhav',           4, 1500.00, 1),
    (@r1_id, 'E', 'E. VISION SCHOOL',         'Vision School',          5, 1500.00, 1),
    (@r1_id, 'F', 'F. I B SINGH (CHITRAKUT)', 'I B Singh (Chitrakut)',  6, 1500.00, 1),
    (@r1_id, 'G', 'G. SHAVAN CHOKDI',         'Shavan Chokdi',          7, 1500.00, 1),
    (@r1_id, 'H', 'H. PARASMANI CHOKDI',      'Parasmani Chokdi',       8, 1500.00, 1),
    (@r1_id, 'I', 'I. NIYAM CHOKDI',          'Niyam Chokdi',           9, 1500.00, 1),
    (@r1_id, 'J', 'J. CANDDEL WOOD',          'Candle Wood',           10, 1500.00, 1),
    (@r1_id, 'K', 'K. GOLDEN POINT',          'Golden Point',          11, 1500.00, 1),
    (@r1_id, 'L', 'L. LA PINOZ PIZZA',        'La Pinoz Pizza',        12, 1500.00, 1),
    (@r1_id, 'M', 'M. CITY CENTER',           'City Center',           13, 1500.00, 1),
    (@r1_id, 'N', 'N. TULSI SOCEITY',         'Tulsi Society',         14, 1500.00, 1),
    (@r1_id, 'O', 'O. MANSI HONDA',           'Mansi Honda',           15, 1500.00, 1),
    (@r1_id, 'P', 'P. SARDAR PARK',           'Sardar Park',           16, 1500.00, 1),
    (@r1_id, 'Q', 'Q. GATTU CHOKDI',          'Gattu Chokdi',          17, 1500.00, 1),
    (@r1_id, 'R', 'R. JOGES PARK (HAVELI)',   'Joges Park (Haveli)',   18, 1500.00, 1),
    (@r1_id, 'S', 'S. AAMRAPALI',             'Aamrapali',             19, 1500.00, 1);

-- 5. Sample Buses (update registration numbers & driver details from Admin panel)
INSERT IGNORE INTO buses (bus_code, registration_no, capacity, driver_name, driver_phone, is_active) VALUES
    ('BUS-01', 'GJ-16-XX-0001', 50, 'Driver 1 (Update)', NULL, 1),
    ('BUS-02', 'GJ-16-XX-0002', 50, 'Driver 2 (Update)', NULL, 1);

SET @bus1_id = (SELECT id FROM buses WHERE bus_code = 'BUS-01' LIMIT 1);
SET @bus2_id = (SELECT id FROM buses WHERE bus_code = 'BUS-02' LIMIT 1);

-- 6. Trips '1' and '2' matching exact Google Form TRIP options
INSERT IGNORE INTO trips (route_id, bus_id, trip_number, trip_name, direction, departure_time, arrival_time, is_active) VALUES
    (@r1_id, @bus1_id, '1', 'Trip 1', 'BOTH', '07:00:00', '08:15:00', 1),
    (@r1_id, @bus2_id, '2', 'Trip 2', 'BOTH', '08:00:00', '09:15:00', 1);

-- 7. App Settings
INSERT IGNORE INTO app_settings (setting_key, setting_value) VALUES
    ('agency_name', 'VR Travels'),
    ('agency_tagline', 'Safe & Reliable College Bus Service'),
    ('agency_phone', ''),
    ('agency_address', ''),
    ('currency_symbol', '₹'),
    ('receipt_prefix', 'VRT'),
    ('default_due_day', '10'),
    ('admission_form_url', '');

-- 8. Default Trip Stop ETAs (placeholder staggered 3-min intervals; editable in Admin)
SET @trip1_id = (SELECT id FROM trips WHERE route_id = @r1_id AND trip_number = '1' LIMIT 1);
SET @trip2_id = (SELECT id FROM trips WHERE route_id = @r1_id AND trip_number = '2' LIMIT 1);

INSERT IGNORE INTO trip_stop_times (trip_id, route_stop_id, pickup_eta_time, drop_eta_time)
SELECT
    @trip1_id,
    id,
    ADDTIME('07:00:00', SEC_TO_TIME((stop_order - 1) * 180)),
    ADDTIME('16:30:00', SEC_TO_TIME((19 - stop_order) * 180))
FROM route_stops WHERE route_id = @r1_id;

INSERT IGNORE INTO trip_stop_times (trip_id, route_stop_id, pickup_eta_time, drop_eta_time)
SELECT
    @trip2_id,
    id,
    ADDTIME('08:00:00', SEC_TO_TIME((stop_order - 1) * 180)),
    ADDTIME('17:30:00', SEC_TO_TIME((19 - stop_order) * 180))
FROM route_stops WHERE route_id = @r1_id;
