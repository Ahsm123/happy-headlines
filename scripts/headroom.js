import http from 'k6/http';

// Fast rate (RATE req/s) i 30 sekunder mod URL.
// Max kapacitet = højeste RATE hvor p95 < 200 ms, 0 fejl og 0 dropped_iterations.
export const options = {
    scenarios: {
        load: {
            executor: 'constant-arrival-rate',
            rate: Number(__ENV.RATE),
            timeUnit: '1s',
            duration: '30s',
            preAllocatedVUs: 200,
            maxVUs: 2000,
        },
    },
    summaryTrendStats: ['avg', 'p(95)', 'max'],
};

export default function () {
    http.get(__ENV.URL);
}
