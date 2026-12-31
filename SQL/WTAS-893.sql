-- WTAS-893: employees not entitled to night / shabbat / holiday meals
-- Run on the ShiftPlanning database BEFORE deploying the site files. Safe to run more than once.
-- NOTE: section 3 replaces Food_GetSetProcedure in full. Compare with the target server's version first;
--       the only change is the "not exists" condition marked WTAS-893.

SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

-- 1. Table
IF OBJECT_ID('dbo.Food_EmpNotEntitled','U') IS NULL
CREATE TABLE dbo.Food_EmpNotEntitled
(
	EmpNo nvarchar(10) NOT NULL CONSTRAINT PK_Food_EmpNotEntitled PRIMARY KEY,
	IsNotEntitled bit NOT NULL,
	UpdateDate datetime NOT NULL CONSTRAINT DF_Food_EmpNotEntitled_UpdateDate DEFAULT (getdate()),
	UpdateBy nvarchar(100) NULL
)
GO

-- 2. Get / set the mark. @IsNotEntitled = null only reads the current value
IF OBJECT_ID('dbo.Food_GetSetEmpNotEntitled','P') IS NULL
	EXEC('CREATE PROCEDURE dbo.Food_GetSetEmpNotEntitled AS RETURN 0')
GO
ALTER PROCEDURE dbo.Food_GetSetEmpNotEntitled
(
	@EmpNo nvarchar(10),
	@IsNotEntitled bit = null,
	@UserId nvarchar(100) = null
)
AS
SET NOCOUNT ON

if @IsNotEntitled is not null
begin
	update Food_EmpNotEntitled
	set IsNotEntitled=@IsNotEntitled, UpdateDate=getdate(), UpdateBy=@UserId
	where EmpNo=@EmpNo

	if @@ROWCOUNT = 0
		insert into Food_EmpNotEntitled(EmpNo, IsNotEntitled, UpdateBy)
		values(@EmpNo, @IsNotEntitled, @UserId)
end

select IsNotEntitled = coalesce((select cast(IsNotEntitled as int) from Food_EmpNotEntitled where EmpNo=@EmpNo), 0)
GO

-- 3. Meal distribution list
--delete from FoodHeaders
--delete from FoodDetails

--select * from FoodHeaders
--select * from FoodDetails

ALTER PROCEDURE [dbo].[Food_GetSetProcedure]
(	
    @Type tinyint = 1,
	@SearchDate date = '2026-03-12',
	@SearchDateEnd date = '2022-12-11',
	@ShiftId int =3,
	@EmpNo nvarchar(50)='51644',
	@AreaId int=11, 
	@FoodHeadersId int = 2,
	@TotalGC1 int=4,
	@TotalWorker int=4,
	--@IsRefresh bit=4,
	@UserId int=1
	
)
AS	

if @Type=1 or @Type=5
begin
 declare @Id int
 declare @TempId int
 --declare @Date date
 --declare @ShiftCode int
 --declare @TotalWorker int
 --declare @TotalGC1 int
 --declare @IsSave bit

 select @Id=Id,@TempId=Id from FoodHeaders 
 where Date=@SearchDate and ShiftCode=@ShiftId

 if @Id is null
 begin
	 insert into FoodHeaders([Date], [ShiftCode], [IsSave], [TotalWorker], [TotalGC1], [UserId])
	 values (@SearchDate,@ShiftId,0,0,0,@UserId)

	 set @Id = SCOPE_IDENTITY()
 end



 if @Type=5 OR @TempId IS NULL
 begin
	delete fd from FoodDetails fd 
 inner join FoodCubes fc on fd.FoodCubesAreaId=fc.AreaId or fd.FoodCubesAreaId=fc.AreaId2--on fc.Id = fd.FoodCubesId
 inner join FoodHeaders fh on fh.Id = fd.FoodHeadersId
 where fd.FoodHeadersId=@Id and (fc.IsEdit=0 or fc.IsEdit is null)  --and fh.IsSave=1

	insert into FoodDetails([EmpNo],RequirementAbb, [FoodCubesAreaId], [FoodHeadersId])

	Select a.EmpNo,r.RequirementAbb,
	case 
		when  r.RequirementAbb in('ט') then 1 
		when (r.RequirementAbb in('-','~') or a.OrgUnitCode in(20000018,20000055)) then 0
		else a.OrgUnitCode
		end,

	@Id -- r.RequirementAbb, a.OrgUnitCode,a.EmpNo,a.SourceAssignmentId 
	from Assignments a
	inner join Requirements r on a.RequirementId = r.RequirementId
	inner join Employees e on e.EmpNo = a.EmpNo and @SearchDate between e.BeginDate and e.EndDate
	where a.ShiftCode = @ShiftId  and a.ShiftDate=@SearchDate  and a.EmpNo is not null
	and ((a.SourceAssignmentId>0 and a.AddedHours=8) or a.SourceAssignmentId is null or a.SourceAssignmentId=0)
	-- WTAS-893: exclude employees marked as not entitled to night/shabbat meals
	and not exists (select 1 from Food_EmpNotEntitled ne where ne.EmpNo = a.EmpNo and ne.IsNotEntitled = 1)
 end


Select EmpName = e.FirstName + ' ' +  e.LastName,e.EmpNo,* from FoodCubes fc
left join FoodDetails fd on (fd.FoodCubesAreaId=fc.AreaId or fd.FoodCubesAreaId=fc.AreaId2) and fd.FoodHeadersId=@Id
left join FoodHeaders fh on fh.Id = fd.FoodHeadersId 
left join Employees e on e.EmpNo = fd.EmpNo and @SearchDate between e.BeginDate and e.EndDate

order by fc.Seq

end

if @Type=2
begin
insert into FoodDetails([EmpNo], [FoodCubesAreaId], [FoodHeadersId])
values(@EmpNo,(select top 1 AreaId from FoodCubes where Id=@AreaId),@FoodHeadersId)




Select EmpName = e.FirstName + ' ' +  e.LastName,* from FoodCubes fc
left join FoodDetails fd on (fd.FoodCubesAreaId=fc.AreaId or fd.FoodCubesAreaId=fc.AreaId2) and fd.FoodHeadersId=@FoodHeadersId
left join FoodHeaders fh on fh.Id = fd.FoodHeadersId 
left join Employees e on e.EmpNo = fd.EmpNo and @SearchDate between e.BeginDate and e.EndDate

order by fc.Seq

end

if @Type=3
begin

delete from FoodDetails where EmpNo=@EmpNo and FoodHeadersId=@FoodHeadersId

Select EmpName = e.FirstName + ' ' +  e.LastName,* from FoodCubes fc
left join FoodDetails fd on (fd.FoodCubesAreaId=fc.AreaId or fd.FoodCubesAreaId=fc.AreaId2) and fd.FoodHeadersId=@FoodHeadersId
left join FoodHeaders fh on fh.Id = fd.FoodHeadersId 
left join Employees e on e.EmpNo = fd.EmpNo and @SearchDate between e.BeginDate and e.EndDate

order by fc.Seq

end

if @Type=4
begin
update FoodHeaders set TotalGC1 = @TotalGC1 , TotalWorker=@TotalWorker,IsSave=1 where Id=@FoodHeadersId


Select EmpName = e.FirstName + ' ' +  e.LastName,* from FoodCubes fc
left join FoodDetails fd on (fd.FoodCubesAreaId=fc.AreaId or fd.FoodCubesAreaId=fc.AreaId2) and fd.FoodHeadersId=@FoodHeadersId
left join FoodHeaders fh on fh.Id = fd.FoodHeadersId 
left join Employees e on e.EmpNo = fd.EmpNo and @SearchDate between e.BeginDate and e.EndDate

order by fc.Seq



end

if @Type=6
begin
 Select 
 
 FoodDateHeb = convert(VARCHAR(10),  Date, 104),
 ShiftCode=cast(ShiftCode as nvarchar),
 
 '' as DayId,

--SELECT DATEPART(WEEKDAY, '2022-12-12')

 fd.EmpNo,
 EmpName = e.FirstName + ' ' +  e.LastName,
 fc.Name,
 '' as EmpType,
 fd.FoodCubesAreaId,
 fh.Date

 
 from FoodHeaders fh
 inner join FoodDetails fd on fh.Id=fd.FoodHeadersId
 left join FoodCubes fc on fc.AreaId = fd.FoodCubesAreaId or fc.AreaId2 = fd.FoodCubesAreaId
 left join Employees e on e.EmpNo = fd.EmpNo and @SearchDate between e.BeginDate and e.EndDate
 where fh.IsSave=1 and fh.Date between @SearchDate and @SearchDateEnd

 Order by fh.Date,ShiftCode,fd.FoodCubesAreaId
end
GO
