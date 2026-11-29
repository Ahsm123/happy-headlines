using HappyHeadlines.Contracts.Profanity;
using HappyHeadlines.ProfanityApi.Data;
using HappyHeadlines.ProfanityApi.Filtering;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HappyHeadlines.ProfanityApi.Controllers;

[ApiController]
[Route("api/v1/profanities")]
public class ProfanitiesController(ProfanityDbContext db, IProfanityFilter filter) : ControllerBase
{
    [HttpPost("filter")]
    public async Task<ActionResult<FilterResult>> Filter([FromBody] FilterRequest request, CancellationToken ct)
    {
        var words = await db.Words.Select(w => w.WordText).ToListAsync(ct);
        return new FilterResult(filter.Filter(request.Text, words));
    }
}
