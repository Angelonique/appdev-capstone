document.addEventListener('DOMContentLoaded', () => {
  lucide.createIcons();

  const sidebar = document.getElementById('sidebar');
  const collapse = document.getElementById('collapseSidebar');
  const mobileMenu = document.getElementById('mobileMenu');
  const overlay = document.getElementById('sidebarOverlay');

  const toast = (message) => {
    let node = document.querySelector('.toast');
    if (!node) {
      node = document.createElement('div');
      node.className = 'toast';
      document.body.appendChild(node);
    }
    node.textContent = message;
    node.classList.add('show');
    window.setTimeout(() => node.classList.remove('show'), 2600);
  };

  document.querySelectorAll('.js-action').forEach((button) => {
    button.addEventListener('click', () => toast(`${button.dataset.action} is ready for the next workflow step.`));
  });

  document.querySelector('.notification')?.addEventListener('click', (event) => {
    event.stopPropagation();
    const menu = document.querySelector('.notification-menu');
    menu?.classList.toggle('show');
  });
  document.querySelector('.top-avatar')?.addEventListener('click', (event) => {
    event.stopPropagation();
    document.querySelector('.profile-menu')?.classList.toggle('show');
  });
  document.querySelector('.sidebar-user button')?.addEventListener('click', () => document.querySelector('.profile-menu')?.classList.toggle('show'));

  document.addEventListener('click', () => {
    document.querySelectorAll('.dropdown.show').forEach((menu) => menu.classList.remove('show'));
  });

  document.querySelectorAll('thead input[type="checkbox"]').forEach((checkbox) => {
    checkbox.addEventListener('change', () => {
      document.querySelectorAll('tbody input[type="checkbox"]').forEach((item) => { item.checked = checkbox.checked; });
    });
  });

  document.addEventListener('keydown', (event) => {
    if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'k') {
      event.preventDefault();
      document.querySelector('.search input')?.focus();
    }
  });

  collapse?.addEventListener('click', () => sidebar.classList.toggle('collapsed'));
  mobileMenu?.addEventListener('click', () => {
    sidebar.classList.add('open');
    overlay.classList.add('show');
  });
  overlay?.addEventListener('click', () => {
    sidebar.classList.remove('open');
    overlay.classList.remove('show');
  });

  const borrowingCanvas = document.getElementById('borrowingChart');
  const trendsScript = document.getElementById('borrowing-trends-data');
  if (borrowingCanvas && window.Chart) {
    const trendsData = trendsScript ? JSON.parse(trendsScript.textContent) : null;
    const initialSeries = trendsData?.six_months || { labels: [], issued: [], returned: [] };

    const borrowingChart = new Chart(borrowingCanvas, {
      type: 'line',
      data: {
        labels: initialSeries.labels,
        datasets: [
          { label: 'Issued', data: initialSeries.issued, borderColor: '#166534', backgroundColor: 'rgba(22,101,52,.08)', fill: true, tension: .38, borderWidth: 2, pointRadius: 3, pointBackgroundColor: '#166534' },
          { label: 'Returned', data: initialSeries.returned, borderColor: '#94a3b8', backgroundColor: 'transparent', tension: .38, borderWidth: 2, pointRadius: 3, pointBackgroundColor: '#94a3b8' }
        ]
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        plugins: { legend: { position: 'top', align: 'end', labels: { boxWidth: 8, boxHeight: 8, usePointStyle: true, font: { family: 'Manrope', size: 10 } } } },
        scales: {
          x: { grid: { display: false }, border: { display: false }, ticks: { font: { family: 'Manrope', size: 10 }, color: '#64748b' } },
          y: { beginAtZero: true, border: { display: false }, grid: { color: '#edf2f7' }, ticks: { precision: 0, font: { family: 'Manrope', size: 10 }, color: '#64748b' } }
        }
      }
    });

    document.getElementById('borrowingTrendRange')?.addEventListener('change', (event) => {
      const series = trendsData?.[event.target.value];
      if (!series) return;
      borrowingChart.data.labels = series.labels;
      borrowingChart.data.datasets[0].data = series.issued;
      borrowingChart.data.datasets[1].data = series.returned;
      borrowingChart.update();
    });
  }

  const categoryCanvas = document.getElementById('categoryChart');
  if (categoryCanvas && window.Chart) {
    const categoryData = (categoryCanvas.dataset.categoryCounts || '').split(',').filter(Boolean).map((item) => item.split(':'));
    const categoryLabels = categoryData.length ? categoryData.map((item) => item[0]) : ['No category'];
    const categoryTotals = categoryData.length ? categoryData.map((item) => Number(item[1])) : [0];
    new Chart(categoryCanvas, {
      type: 'doughnut',
      data: { labels: categoryLabels, datasets: [{ data: categoryTotals, backgroundColor: ['#166534', '#22c55e', '#86efac', '#d1fae5', '#94a3b8'], borderWidth: 0, hoverOffset: 4 }] },
      options: { responsive: true, maintainAspectRatio: false, cutout: '72%', plugins: { legend: { display: false }, tooltip: { bodyFont: { family: 'Manrope' } } } }
    });
  }
});

// Dark/Light Theme Toggle & Moving Background Particles
(() => {
  const root = document.documentElement;
  const savedTheme = localStorage.getItem('uniequip_theme') || 'light';
  if (savedTheme === 'dark') root.setAttribute('data-theme', 'dark');

  document.addEventListener('DOMContentLoaded', () => {
    const toggleBtn = document.getElementById('themeToggle');
    const syncIcon = () => {
      if (!toggleBtn) return;
      const isDark = root.getAttribute('data-theme') === 'dark';
      toggleBtn.innerHTML = `<i data-lucide="${isDark ? 'sun' : 'moon'}"></i>`;
      if (window.lucide) lucide.createIcons();
    };
    syncIcon();
    toggleBtn?.addEventListener('click', () => {
      const next = root.getAttribute('data-theme') === 'dark' ? 'light' : 'dark';
      if (next === 'dark') root.setAttribute('data-theme', 'dark');
      else root.removeAttribute('data-theme');
      localStorage.setItem('uniequip_theme', next);
      syncIcon();
    });

    const canvas = document.getElementById('bgParticles');
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    let width = (canvas.width = window.innerWidth);
    let height = (canvas.height = window.innerHeight);
    window.addEventListener('resize', () => {
      width = canvas.width = window.innerWidth;
      height = canvas.height = window.innerHeight;
    });

    const particles = Array.from({ length: 40 }, () => ({
      x: Math.random() * width,
      y: Math.random() * height,
      vx: (Math.random() - 0.5) * 0.45,
      vy: (Math.random() - 0.5) * 0.45,
      r: Math.random() * 2.2 + 1.2,
    }));

    const draw = () => {
      const isDark = root.getAttribute('data-theme') === 'dark';
      ctx.clearRect(0, 0, width, height);
      const dotColor = isDark ? 'rgba(74, 222, 128, 0.35)' : 'rgba(22, 101, 52, 0.22)';
      const lineColor = isDark ? 'rgba(74, 222, 128, 0.10)' : 'rgba(22, 101, 52, 0.08)';

      for (let i = 0; i < particles.length; i++) {
        const p = particles[i];
        p.x += p.vx;
        p.y += p.vy;
        if (p.x < 0 || p.x > width) p.vx *= -1;
        if (p.y < 0 || p.y > height) p.vy *= -1;

        ctx.beginPath();
        ctx.arc(p.x, p.y, p.r, 0, Math.PI * 2);
        ctx.fillStyle = dotColor;
        ctx.fill();

        for (let j = i + 1; j < particles.length; j++) {
          const q = particles[j];
          const dx = p.x - q.x;
          const dy = p.y - q.y;
          if (dx * dx + dy * dy < 13000) {
            ctx.beginPath();
            ctx.moveTo(p.x, p.y);
            ctx.lineTo(q.x, q.y);
            ctx.strokeStyle = lineColor;
            ctx.lineWidth = 1;
            ctx.stroke();
          }
        }
      }
      requestAnimationFrame(draw);
    };
    draw();
  });
})();

// SweetAlert2 Integration (Flash Messages & Logout Confirmation)
document.addEventListener('DOMContentLoaded', () => {
  if (!window.Swal) return;

  const alerts = document.querySelectorAll('.alert');
  if (alerts.length > 0) {
    const first = alerts[0];
    const isError = first.classList.contains('error') || first.classList.contains('danger');
    const isWarning = first.classList.contains('warning');
    Swal.fire({
      toast: true,
      position: 'top-end',
      icon: isError ? 'error' : isWarning ? 'warning' : 'success',
      title: first.textContent.trim(),
      showConfirmButton: false,
      timer: 3200,
      timerProgressBar: true,
    });
    alerts.forEach((el) => { el.style.display = 'none'; });
  }

  document.querySelectorAll('a[href*="logout"]').forEach((link) => {
    link.addEventListener('click', (event) => {
      event.preventDefault();
      const targetUrl = link.getAttribute('href');
      Swal.fire({
        title: 'Sign out?',
        text: 'Are you sure you want to log out of UniEquip?',
        icon: 'question',
        showCancelButton: true,
        confirmButtonColor: '#166534',
        cancelButtonColor: '#64748b',
        confirmButtonText: 'Yes, sign out',
      }).then((result) => {
        if (result.isConfirmed && targetUrl) {
          window.location.href = targetUrl;
        }
      });
    });
  });
});
