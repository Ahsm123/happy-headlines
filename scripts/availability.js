import http from 'k6/http';

// Stigende trafik: 50 -> 400 req/s over 60 s mod URL.
// Availability = 1 - http_req_failed.
export const options = {
    scenarios: {
        stigende: {
            executor: 'ramping-arrival-rate',
            startRate: 50,
            timeUnit: '1s',
            stages: [{ target: 400, duration: '60s' }],
            preAllocatedVUs: 100,
            maxVUs: 1000,
        },
    },
    summaryTrendStats: ['avg', 'p(95)', 'max'],
};

export default function () {
    http.get(__ENV.URL, { timeout: '5s' });
}
