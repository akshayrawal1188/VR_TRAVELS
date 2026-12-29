<?php
/** @var array<string, mixed> $options */
/** @var string $submitUrl */
$e = static fn(mixed $v): string => htmlspecialchars((string) ($v ?? ''), ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
$agencyName = (string) ($options['agency_name'] ?? 'VR Travels');
$tagline = (string) ($options['agency_tagline'] ?? 'Safe & Reliable College Bus Service');
$formSlug = (string) ($options['form_slug'] ?? 'default');
$formTitle = (string) ($options['form_title'] ?? 'STUDENT INFORMATION');
$formSubtitle = trim((string) ($options['form_subtitle'] ?? ''));
$isOpen = (bool) ($options['is_open'] ?? true);
$routeCode = $options['route_code'] ?? null;
$routeName = $options['route_name'] ?? null;
$stops = is_array($options['stops'] ?? null) ? $options['stops'] : [];
$trips = is_array($options['trips'] ?? null) ? $options['trips'] : [];
?>
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title><?= $e($agencyName) ?> — Student Bus Admission Form</title>
  <style>
    :root {
      --primary: #365F66;
      --primary-dark: #234146;
      --accent: #DB9409;
      --accent-gold: #F8BB09;
      --cream: #FAEFDA;
      --bg: #F4EFE3;
      --card: #FFFFFF;
      --text: #1E293B;
      --muted: #64748B;
      --border: #DFD8C8;
      --danger: #B91C1C;
      --danger-bg: #FEE2E2;
      --success: #15803D;
      --success-bg: #DCFCE7;
    }

    * { box-sizing: border-box; }
    body {
      margin: 0;
      padding: 20px 14px 48px;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif;
      background: var(--bg);
      color: var(--text);
      line-height: 1.45;
    }

    .container {
      max-width: 640px;
      margin: 0 auto;
    }

    .hero {
      background: linear-gradient(135deg, var(--primary) 0%, var(--primary-dark) 100%);
      color: #FFFFFF;
      border-radius: 16px;
      padding: 26px 24px 22px;
      border-top: 8px solid var(--accent-gold);
      box-shadow: 0 8px 24px rgba(35, 65, 70, 0.14);
      margin-bottom: 14px;
    }
    .brand-row {
      display: flex;
      align-items: center;
      gap: 12px;
      margin-bottom: 8px;
    }
    .logo-circle {
      width: 44px;
      height: 44px;
      border-radius: 50%;
      background: var(--accent-gold);
      color: var(--primary-dark);
      display: flex;
      align-items: center;
      justify-content: center;
      font-weight: 900;
      font-size: 18px;
      flex-shrink: 0;
    }
    .hero h1 {
      margin: 0;
      font-size: 22px;
      font-weight: 800;
      letter-spacing: 0.2px;
    }
    .hero .subtitle {
      margin: 2px 0 0;
      font-size: 13px;
      color: var(--cream);
    }
    .hero .note {
      margin: 14px 0 0;
      padding-top: 12px;
      border-top: 1px solid rgba(255, 255, 255, 0.2);
      font-size: 13px;
      color: #F8FAFC;
    }
    .req-star {
      color: #DC2626;
      font-weight: 700;
      margin-left: 3px;
    }

    .card {
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 14px;
      padding: 18px 20px;
      margin-bottom: 12px;
      box-shadow: 0 1px 4px rgba(0, 0, 0, 0.03);
    }
    .card.invalid {
      border-color: var(--danger);
      box-shadow: 0 0 0 2px rgba(185, 28, 28, 0.12);
    }
    .q-label {
      display: block;
      font-size: 15px;
      font-weight: 700;
      color: var(--primary-dark);
      margin-bottom: 10px;
    }
    .q-hint {
      display: block;
      font-size: 12px;
      color: var(--muted);
      margin-top: -6px;
      margin-bottom: 10px;
    }

    input[type="text"],
    input[type="tel"],
    textarea {
      width: 100%;
      padding: 11px 13px;
      font-size: 15px;
      font-family: inherit;
      color: var(--text);
      border: 1px solid #CBD5E1;
      border-radius: 10px;
      background: #FFFEFC;
      outline: none;
      transition: border-color 0.15s ease, box-shadow 0.15s ease;
    }
    input:focus, textarea:focus {
      border-color: var(--primary);
      box-shadow: 0 0 0 3px rgba(54, 95, 102, 0.14);
    }
    textarea {
      min-height: 84px;
      resize: vertical;
    }

    .radio-grid {
      display: flex;
      flex-direction: column;
      gap: 7px;
      max-height: 360px;
      overflow-y: auto;
      padding-right: 4px;
    }
    .radio-option {
      display: flex;
      align-items: center;
      gap: 10px;
      padding: 9px 12px;
      border: 1px solid var(--border);
      border-radius: 10px;
      cursor: pointer;
      transition: background 0.12s ease, border-color 0.12s ease;
      font-size: 14px;
      font-weight: 500;
    }
    .radio-option:hover {
      background: var(--cream);
    }
    .radio-option input[type="radio"] {
      width: 18px;
      height: 18px;
      accent-color: var(--primary);
      cursor: pointer;
      flex-shrink: 0;
    }
    .radio-option.selected {
      background: var(--cream);
      border-color: var(--accent);
      font-weight: 700;
      color: var(--primary-dark);
    }

    .trip-row {
      display: flex;
      flex-wrap: wrap;
      gap: 10px;
    }
    .trip-row .radio-option {
      flex: 1 1 140px;
      justify-content: flex-start;
    }

    .error-banner {
      display: none;
      background: var(--danger-bg);
      color: var(--danger);
      border: 1px solid #FCA5A5;
      border-radius: 12px;
      padding: 12px 14px;
      font-size: 13.5px;
      font-weight: 600;
      margin-bottom: 12px;
    }
    .field-err {
      display: none;
      color: var(--danger);
      font-size: 12px;
      font-weight: 600;
      margin-top: 6px;
    }

    .actions {
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
      margin-top: 16px;
    }
    .btn-submit {
      flex: 1;
      background: var(--primary);
      color: #FFFFFF;
      border: none;
      border-radius: 12px;
      padding: 14px 24px;
      font-size: 15.5px;
      font-weight: 700;
      cursor: pointer;
      transition: background 0.15s ease, transform 0.08s ease;
    }
    .btn-submit:hover { background: var(--primary-dark); }
    .btn-submit:active { transform: translateY(1px); }
    .btn-submit:disabled { opacity: 0.65; cursor: not-allowed; }
    .btn-clear {
      background: transparent;
      border: 1px solid var(--border);
      color: var(--muted);
      border-radius: 12px;
      padding: 13px 16px;
      font-size: 14px;
      font-weight: 600;
      cursor: pointer;
    }
    .btn-clear:hover { color: var(--primary-dark); border-color: var(--primary); }

    .success-card {
      display: none;
      text-align: center;
      padding: 32px 24px;
    }
    .success-icon {
      width: 64px;
      height: 64px;
      margin: 0 auto 14px;
      border-radius: 50%;
      background: var(--success-bg);
      color: var(--success);
      font-size: 32px;
      font-weight: 800;
      display: flex;
      align-items: center;
      justify-content: center;
    }
    .ref-pill {
      display: inline-block;
      margin: 12px 0;
      padding: 6px 14px;
      border-radius: 20px;
      background: var(--cream);
      border: 1px solid var(--accent);
      color: var(--primary-dark);
      font-weight: 800;
      font-size: 14px;
    }
    .summary-box {
      text-align: left;
      background: #F8FAFC;
      border: 1px solid #E2E8F0;
      border-radius: 12px;
      padding: 12px 14px;
      margin: 14px 0 18px;
      font-size: 13.5px;
    }
    .summary-box div { margin: 4px 0; }
    .hp { display: none !important; }
    footer {
      text-align: center;
      font-size: 12px;
      color: var(--muted);
      margin-top: 22px;
    }
  </style>
</head>
<body>
  <div class="container">
    <div class="hero">
      <div class="brand-row">
        <div class="logo-circle">VR</div>
        <div>
          <h1><?= $e($agencyName) ?></h1>
          <p class="subtitle"><?= $e($tagline) ?></p>
        </div>
      </div>
      <p class="note">
        <strong><?= $e($formTitle) ?></strong>
        <?php if ($routeCode): ?>
          <span style="display:inline-block;margin-left:6px;padding:2px 9px;border-radius:12px;background:rgba(248,187,9,0.22);color:#FDE047;font-size:11.5px;font-weight:700;">
            <?= $e($routeCode) ?><?= $routeName ? ' · ' . $e($routeName) : '' ?>
          </span>
        <?php endif; ?>
        <br>
        <?php if ($formSubtitle !== ''): ?>
          <?= $e($formSubtitle) ?>
        <?php else: ?>
          Fill out all required (<span style="color:#FDE047;">*</span>) details below to apply for college bus service. Once Admin approves your application, you will receive your login credentials.
        <?php endif; ?>
      </p>
    </div>

    <?php if (!$isOpen): ?>
      <div class="card" style="text-align:center;padding:34px 24px;">
        <h2 style="margin:0 0 8px;color:var(--primary-dark);">Applications Closed</h2>
        <p style="margin:0;color:var(--muted);font-size:14px;">
          This admission form is currently closed and not accepting new responses. Please contact <strong><?= $e($agencyName) ?></strong> for assistance.
        </p>
      </div>
    <?php else: ?>
    <div id="errorBanner" class="error-banner" role="alert"></div>

    <form id="admissionForm" novalidate>
      <!-- Honeypot spam trap -->
      <input type="text" name="website" class="hp" tabindex="-1" autocomplete="off">
      <input type="hidden" id="form_slug" value="<?= $e($formSlug) ?>">

      <!-- 1. PICK UP (STOP) -->
      <div class="card" data-field="pickup_stop_raw">
        <label class="q-label">PICK UP (STOP)<span class="req-star">*</span></label>
        <span class="q-hint">Select your nearest boarding stop</span>
        <div class="radio-grid" id="stopsList">
          <?php foreach ($stops as $stop): ?>
            <label class="radio-option">
              <input type="radio"
                     name="pickup_stop_raw"
                     value="<?= $e($stop['form_option_label']) ?>"
                     data-stop-id="<?= $e($stop['id'] ?? '') ?>"
                     required>
              <span><?= $e($stop['display_option'] ?? $stop['form_option_label']) ?></span>
            </label>
          <?php endforeach; ?>
        </div>
        <div class="field-err" id="err_pickup_stop_raw">Please select a pickup stop.</div>
      </div>

      <!-- 2. Name -->
      <div class="card" data-field="full_name">
        <label class="q-label" for="full_name">Name<span class="req-star">*</span></label>
        <input type="text" id="full_name" name="full_name" placeholder="Enter your full name" maxlength="150" required>
        <div class="field-err" id="err_full_name">Please enter your full name.</div>
      </div>

      <!-- 3. TRIP -->
      <div class="card" data-field="trip_choice">
        <label class="q-label">TRIP<span class="req-star">*</span></label>
        <span class="q-hint">Choose your preferred bus trip</span>
        <div class="trip-row" id="tripsList">
          <?php foreach ($trips as $trip): ?>
            <label class="radio-option">
              <input type="radio"
                     name="trip_choice"
                     value="<?= $e($trip['trip_number']) ?>"
                     data-trip-id="<?= $e($trip['id'] ?? '') ?>"
                     required>
              <span><?= $e($trip['display_label'] ?? $trip['trip_name']) ?></span>
            </label>
          <?php endforeach; ?>
        </div>
        <div class="field-err" id="err_trip_choice">Please select a trip.</div>
      </div>

      <!-- 4. Address -->
      <div class="card" data-field="address">
        <label class="q-label" for="address">Address<span class="req-star">*</span></label>
        <textarea id="address" name="address" placeholder="Enter your full home address" maxlength="1000" required></textarea>
        <div class="field-err" id="err_address">Please enter your home address.</div>
      </div>

      <!-- 5. Phone number -->
      <div class="card" data-field="phone_number">
        <label class="q-label" for="phone_number">Phone number<span class="req-star">*</span></label>
        <span class="q-hint">10-digit student mobile number (used for app login after approval)</span>
        <input type="tel" id="phone_number" name="phone_number" placeholder="e.g. 9876543210" inputmode="numeric" maxlength="15" required>
        <div class="field-err" id="err_phone_number">Enter a valid 10-digit mobile number.</div>
      </div>

      <!-- 6. FATHER MOB. NO. -->
      <div class="card" data-field="father_mobile_no">
        <label class="q-label" for="father_mobile_no">FATHER MOB. NO.<span class="req-star">*</span></label>
        <span class="q-hint">10-digit father / guardian mobile number</span>
        <input type="tel" id="father_mobile_no" name="father_mobile_no" placeholder="e.g. 9876501234" inputmode="numeric" maxlength="15" required>
        <div class="field-err" id="err_father_mobile_no">Enter a valid 10-digit mobile number.</div>
      </div>

      <!-- 7. Department -->
      <div class="card" data-field="department">
        <label class="q-label" for="department">Department<span class="req-star">*</span></label>
        <input type="text" id="department" name="department" placeholder="e.g. CE, IT, Mechanical, BBA" maxlength="120" required>
        <div class="field-err" id="err_department">Please enter your department.</div>
      </div>

      <div class="actions">
        <button type="button" class="btn-clear" id="clearBtn">Clear form</button>
        <button type="submit" class="btn-submit" id="submitBtn">Submit Application</button>
      </div>
    </form>

    <div class="card success-card" id="successCard">
      <div class="success-icon">&#10003;</div>
      <h2 style="margin:0;color:var(--primary-dark);">Application Submitted!</h2>
      <p style="color:var(--muted);margin:8px 0 0;">
        Thank you for registering with <strong><?= $e($agencyName) ?></strong>. Your form is now pending Admin approval.
      </p>
      <div class="ref-pill" id="refPill">Reference: ADM-0000</div>
      <div class="summary-box" id="summaryBox"></div>
      <button type="button" class="btn-submit" id="submitAnotherBtn">Submit another response</button>
    </div>

    <?php endif; ?>

    <footer>
      Powered by <?= $e($agencyName) ?> · Student Admission Portal
    </footer>
  </div>

  <?php if ($isOpen): ?>
  <script>
    (function () {
      const SUBMIT_URL = <?= json_encode($submitUrl, JSON_UNESCAPED_SLASHES) ?>;
      const form = document.getElementById('admissionForm');
      const errorBanner = document.getElementById('errorBanner');
      const submitBtn = document.getElementById('submitBtn');
      const clearBtn = document.getElementById('clearBtn');
      const successCard = document.getElementById('successCard');
      const refPill = document.getElementById('refPill');
      const summaryBox = document.getElementById('summaryBox');
      const submitAnotherBtn = document.getElementById('submitAnotherBtn');

      function updateRadioStyles() {
        document.querySelectorAll('.radio-option').forEach(function (label) {
          const input = label.querySelector('input[type="radio"]');
          label.classList.toggle('selected', Boolean(input && input.checked));
        });
      }
      document.addEventListener('change', function (e) {
        if (e.target && e.target.type === 'radio') {
          updateRadioStyles();
          clearFieldError(e.target.name);
        }
      });

      function cleanDigits(val) {
        let d = String(val || '').replace(/\D+/g, '');
        if (d.length === 12 && d.startsWith('91')) d = d.slice(2);
        if (d.length === 11 && d.startsWith('0')) d = d.slice(1);
        return d;
      }

      function clearFieldError(name) {
        const card = document.querySelector('[data-field="' + name + '"]');
        const err = document.getElementById('err_' + name);
        if (card) card.classList.remove('invalid');
        if (err) err.style.display = 'none';
      }

      function setFieldError(name, msg) {
        const card = document.querySelector('[data-field="' + name + '"]');
        const err = document.getElementById('err_' + name);
        if (card) card.classList.add('invalid');
        if (err) {
          if (msg) err.textContent = msg;
          err.style.display = 'block';
        }
      }

      function showBanner(msg) {
        errorBanner.textContent = msg;
        errorBanner.style.display = 'block';
        errorBanner.scrollIntoView({ behavior: 'smooth', block: 'center' });
      }

      ['full_name', 'address', 'phone_number', 'father_mobile_no', 'department'].forEach(function (name) {
        const el = document.getElementById(name);
        if (el) el.addEventListener('input', function () { clearFieldError(name); });
      });

      clearBtn.addEventListener('click', function () {
        form.reset();
        updateRadioStyles();
        errorBanner.style.display = 'none';
        document.querySelectorAll('.card.invalid').forEach(c => c.classList.remove('invalid'));
        document.querySelectorAll('.field-err').forEach(e => e.style.display = 'none');
      });

      submitAnotherBtn.addEventListener('click', function () {
        form.reset();
        updateRadioStyles();
        successCard.style.display = 'none';
        form.style.display = 'block';
        errorBanner.style.display = 'none';
        window.scrollTo({ top: 0, behavior: 'smooth' });
      });

      form.addEventListener('submit', async function (e) {
        e.preventDefault();
        errorBanner.style.display = 'none';
        document.querySelectorAll('.card.invalid').forEach(c => c.classList.remove('invalid'));
        document.querySelectorAll('.field-err').forEach(el => el.style.display = 'none');

        const stopEl = form.querySelector('input[name="pickup_stop_raw"]:checked');
        const tripEl = form.querySelector('input[name="trip_choice"]:checked');
        const stop = (stopEl || {}).value || '';
        const selectedStopId = stopEl ? Number(stopEl.getAttribute('data-stop-id') || 0) : 0;
        const trip = (tripEl || {}).value || '';
        const selectedTripId = tripEl ? Number(tripEl.getAttribute('data-trip-id') || 0) : 0;
        const formSlug = (document.getElementById('form_slug') || {}).value || 'default';
        const fullName = document.getElementById('full_name').value.trim();
        const address = document.getElementById('address').value.trim();
        const phone = cleanDigits(document.getElementById('phone_number').value);
        const fatherPhone = cleanDigits(document.getElementById('father_mobile_no').value);
        const department = document.getElementById('department').value.trim();

        let firstInvalid = null;
        if (!stop) { setFieldError('pickup_stop_raw'); firstInvalid = firstInvalid || 'pickup_stop_raw'; }
        if (fullName.length < 2) { setFieldError('full_name'); firstInvalid = firstInvalid || 'full_name'; }
        if (!trip) { setFieldError('trip_choice'); firstInvalid = firstInvalid || 'trip_choice'; }
        if (address.length < 3) { setFieldError('address'); firstInvalid = firstInvalid || 'address'; }
        if (phone.length !== 10) { setFieldError('phone_number'); firstInvalid = firstInvalid || 'phone_number'; }
        if (fatherPhone.length !== 10) { setFieldError('father_mobile_no'); firstInvalid = firstInvalid || 'father_mobile_no'; }
        if (!department) { setFieldError('department'); firstInvalid = firstInvalid || 'department'; }

        if (firstInvalid) {
          const target = document.querySelector('[data-field="' + firstInvalid + '"]');
          if (target) target.scrollIntoView({ behavior: 'smooth', block: 'center' });
          return;
        }

        submitBtn.disabled = true;
        submitBtn.textContent = 'Submitting...';
        try {
          const resp = await fetch(SUBMIT_URL, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({
              website: form.querySelector('input[name="website"]').value,
              form_slug: formSlug,
              pickup_stop_raw: stop,
              selected_stop_id: selectedStopId > 0 ? selectedStopId : null,
              full_name: fullName,
              trip_choice: trip,
              selected_trip_id: selectedTripId > 0 ? selectedTripId : null,
              address: address,
              phone_number: phone,
              father_mobile_no: fatherPhone,
              department: department,
            }),
          });
          const payload = await resp.json().catch(function () { return {}; });
          if (!resp.ok || payload.success === false) {
            showBanner(payload.message || 'Could not submit your application. Please try again.');
            return;
          }

          const data = payload.data || {};
          refPill.textContent = 'Reference: ' + (data.reference_no || ('ADM-' + (data.id || '')));
          summaryBox.textContent = '';
          [
            ['Name', fullName],
            ['Pick Up (Stop)', data.pickup_stop_raw || stop],
            ['Trip', data.trip_label || ('Trip ' + trip)],
            ['Phone', phone],
            ['Father Mob. No.', fatherPhone],
            ['Department', department],
          ].forEach(function (pair) {
            const row = document.createElement('div');
            const b = document.createElement('strong');
            b.textContent = pair[0] + ': ';
            row.appendChild(b);
            row.appendChild(document.createTextNode(pair[1]));
            summaryBox.appendChild(row);
          });

          form.style.display = 'none';
          successCard.style.display = 'block';
          window.scrollTo({ top: 0, behavior: 'smooth' });
        } catch (err) {
          showBanner('Network error. Please check your connection and try again.');
        } finally {
          submitBtn.disabled = false;
          submitBtn.textContent = 'Submit Application';
        }
      });
    })();
  </script>
  <?php endif; ?>
</body>
</html>
