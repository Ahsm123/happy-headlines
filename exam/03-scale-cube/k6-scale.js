import http from 'k6/http';

// Fast rate (RATE req/s) i 30 s mod tilfældige Europe-artikler.
// BASE vælger målet: én klon direkte (http://article-api-1:8080) eller nginx (http://article-lb).
export const options = {
    scenarios: {
        valgnat: {
            executor: 'constant-arrival-rate',
            rate: Number(__ENV.RATE || 100), timeUnit: '1s', duration: '30s',
            preAllocatedVUs: 50, maxVUs: 300,
        },
    },
    thresholds: { http_req_duration: ['p(95)<200'] },
};

export default function () {
    const i = Math.floor(Math.random() * 1000) + 1;
    const id = `00000000-0000-0000-0000-${String(i).padStart(12, '0')}`;
    const base = __ENV.BASE || 'http://article-lb';
    http.get(`${base}/api/v1/regions/${__ENV.REGION || 'Europe'}/articles/${id}`);
}
