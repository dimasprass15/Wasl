/**
 * WASL PROMOTIONAL LANDING PAGE - JAVASCRIPT
 * Ultra-Lightweight, Zero-Dependency, Pure Vanilla JS
 */

// =============================================================================
// KONFIGURASI WHATSAPP ADMIN (Ganti nomor di sini kapan saja)
// Format nomor: 628xxxxxxxxxx (tanpa tanda + atau spasi)
// =============================================================================
const WASL_CONFIG = {
  // Ganti dengan nomor WhatsApp Admin Anda:
  waPhone: '6281234567890', 
  
  // Template Pesan WhatsApp:
  messages: {
    general: "Assalamu'alaikum Admin Wasl, saya ingin bertanya dan konsultasi mengenai aplikasi talaqqi Wasl.",
    demo: "Assalamu'alaikum Admin Wasl, saya tertarik untuk mencoba demo / uji coba ruang kelas talaqqi Wasl.",
    institution: "Assalamu'alaikum Admin Wasl, saya mewakili Lembaga / Pesantren / Rumah Qur'an dan ingin berkonsultasi mengenai paket kerja sama Wasl.",
    privateTeacher: "Assalamu'alaikum Admin Wasl, saya Guru / Pengajar Al-Qur'an dan ingin menggunakan Wasl untuk kelas talaqqi privat saya.",
  }
};

/**
 * Membuka WhatsApp secara langsung dengan pesan yang telah disiapkan
 * @param {string} intent - 'general' | 'demo' | 'institution' | 'privateTeacher'
 */
function openWhatsApp(intent = 'general') {
  const phone = WASL_CONFIG.waPhone.replace(/[^0-9]/g, '');
  const text = WASL_CONFIG.messages[intent] || WASL_CONFIG.messages.general;
  const encodedText = encodeURIComponent(text);
  const waUrl = `https://wa.me/${phone}?text=${encodedText}`;
  window.open(waUrl, '_blank', 'noopener,noreferrer');
}

// =============================================================================
// DOM CONTENT LOADED EVENT LISTENERS
// =============================================================================
document.addEventListener('DOMContentLoaded', () => {
  // 1. Sticky Header Blur Effect on Scroll
  const header = document.querySelector('.site-header');
  window.addEventListener('scroll', () => {
    if (window.scrollY > 30) {
      header.classList.add('scrolled');
    } else {
      header.classList.remove('scrolled');
    }
  }, { passive: true });

  // 2. Mobile Navigation Toggle
  const menuToggle = document.querySelector('.mobile-menu-toggle');
  const navLinks = document.querySelector('.nav-links');
  
  if (menuToggle && navLinks) {
    menuToggle.addEventListener('click', () => {
      navLinks.classList.toggle('show');
      const isExpanded = navLinks.classList.contains('show');
      menuToggle.setAttribute('aria-expanded', isExpanded);
      menuToggle.innerHTML = isExpanded ? '✕' : '☰';
    });

    // Close menu when clicking a link
    document.querySelectorAll('.nav-link').forEach(link => {
      link.addEventListener('click', () => {
        navLinks.classList.remove('show');
        menuToggle.setAttribute('aria-expanded', 'false');
        menuToggle.innerHTML = '☰';
      });
    });
  }

  // 3. FAQ Accordion Logic
  const faqItems = document.querySelectorAll('.faq-item');
  faqItems.forEach(item => {
    const questionBtn = item.querySelector('.faq-question');
    questionBtn.addEventListener('click', () => {
      const isActive = item.classList.contains('active');
      
      // Close all items
      faqItems.forEach(i => i.classList.remove('active'));
      
      // If it wasn't active, open this one
      if (!isActive) {
        item.classList.add('active');
      }
    });
  });

  // 4. Attach WhatsApp CTA Events
  document.querySelectorAll('[data-wa-intent]').forEach(btn => {
    btn.addEventListener('click', (e) => {
      e.preventDefault();
      const intent = btn.getAttribute('data-wa-intent') || 'general';
      openWhatsApp(intent);
    });
  });

  // 5. Intersection Observer for Scroll Fade In
  const observerOptions = {
    threshold: 0.1,
    rootMargin: '0px 0px -40px 0px'
  };

  const revealObserver = new IntersectionObserver((entries, observer) => {
    entries.forEach(entry => {
      if (entry.isIntersecting) {
        entry.target.style.opacity = '1';
        entry.target.style.transform = 'translateY(0)';
        observer.unobserve(entry.target);
      }
    });
  }, observerOptions);

  document.querySelectorAll('.feature-card, .mode-card, .step-card, .audience-card, .faq-item').forEach(el => {
    el.style.opacity = '0';
    el.style.transform = 'translateY(24px)';
    el.style.transition = 'opacity 0.6s cubic-bezier(0.16, 1, 0.3, 1), transform 0.6s cubic-bezier(0.16, 1, 0.3, 1)';
    revealObserver.observe(el);
  });
});
