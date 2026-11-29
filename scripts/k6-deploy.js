import http from 'k6/http';
import { check } from 'k6';

// 20 req/s i 3 minutter mod nginx, mens pipelinen udskifter én article-api ad gangen.
// http_req_failed skal blive på 0 %, ellers var der nedetid under deploy.
export const options = {
    scenarios: {
        load: {
            executor: 'constant-arrival-rate',
            rate: 20,
            timeUnit: '1s',
            duration: '3m',
            preAllocatedVUs: 20,
            maxVUs: 200,
        },
    },
    summaryTrendStats: ['avg', 'p(95)', 'max'],
};

export default function () {
    const r = http.get('http://article-lb/api/v1/latest/articles?count=5');
    check(r, { 'status 200': (res) => res.status === 200 });
}
