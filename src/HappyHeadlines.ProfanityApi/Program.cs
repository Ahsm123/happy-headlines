using Microsoft.EntityFrameworkCore;
using HappyHeadlines.ProfanityApi.Data;
using HappyHeadlines.ProfanityApi.Filtering;
using HappyHeadlines.ServiceDefaults.Extensions;

var builder = WebApplication.CreateBuilder(args);

// Shared
builder.AddServiceDefaults();

// Data
builder.Services.AddDbContext<ProfanityDbContext>(options => options
    .UseNpgsql(builder.Configuration.GetConnectionString("Database") ??
               throw new InvalidOperationException("Missing ConnectionStrings:Database")));

builder.Services.AddSingleton<IProfanityFilter, ProfanityFilter>();

builder.Services.AddControllers();
builder.Services.AddOpenApi();

var app = builder.Build();

if (args.Contains("migrate"))
{
    using var scope = app.Services.CreateScope();
    var db = scope.ServiceProvider.GetRequiredService<ProfanityDbContext>();
    db.Database.Migrate();
    return;
}

app.UseServiceDefaults();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

app.MapControllers();
app.Run();
