using HappyHeadlines.ArticleApi.Data;
using HappyHeadlines.Contracts.Articles;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HappyHeadlines.ArticleApi.Controllers;

//X-Threads = antal threads i threadpool

[ApiController]
[Route("demo")]
public class DemoController(ICoordinator coordinator) : ControllerBase
{
    [HttpGet("sync")]
    public IActionResult Sync()
    {
        using var db = coordinator.GetArticleDbContext(Region.Europe);
        db.Database.ExecuteSqlRaw("SELECT pg_sleep(0.05)");
        var list = db.Articles.OrderByDescending(a => a.PublishDate).Take(50)
            .Select(a => new { a.Id, a.Title }).ToList();
        Response.Headers["X-Threads"] = ThreadPool.ThreadCount.ToString();
        return Ok(list);
    }

    [HttpGet("async")]
    public async Task<IActionResult> Async(CancellationToken ct)
    {
        await using var db = coordinator.GetArticleDbContext(Region.Europe);
        await db.Database.ExecuteSqlRawAsync("SELECT pg_sleep(0.05)", ct);
        var list = await db.Articles.OrderByDescending(a => a.PublishDate).Take(50)
            .Select(a => new { a.Id, a.Title }).ToListAsync(ct);
        Response.Headers["X-Threads"] = ThreadPool.ThreadCount.ToString();
        return Ok(list);
    }
}
