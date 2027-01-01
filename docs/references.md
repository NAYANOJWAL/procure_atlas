# References

## Dataset

1. Van Dongen, B. F. (2019). *BPI Challenge 2019*. 4TU.ResearchData.  
   https://doi.org/10.4121/uuid:d06aff4b-79f0-45e6-8ec8-e19730c248f1  
   *Role in ProcureAtlas:* Source procurement XES event log providing the purchase line items, event timestamps, organizational attributes and purchasing categories.

2. ICPM 2019. *BPI Challenge 2019*.  
   https://icpmconference.org/2019/icpm-2019/contests-challenges/bpi-challenge-2019/  
   *Role in ProcureAtlas:* Competition specification and domain context covering procurement matching categories and compliance questions.

## Methodological and Technical References

3. Microsoft Learn. *Prepare processes and data*. Updated September 1, 2026.  
   https://learn.microsoft.com/en-us/power-automate/process-mining-processes-and-data  
   *Relevance:* Explains core event-log requirements including case identifiers, activity names and timestamps supported in ProcureAtlas data preparation and schema design.

4. Microsoft Learn. *Normalized schema JSON authoring*. Updated August 17, 2026.  
   https://learn.microsoft.com/en-us/power-automate/process-mining-normalized-import-authoring-guide  
   *Relevance:* Supports separating case-level attributes (`cases`, `case_metrics`) from event-level records (`events`) linked by `case_id` rather than flattening logs into a single wide table.

5. PostgreSQL Global Development Group. *PostgreSQL 18 Documentation — Window Functions and Aggregate Functions*. PostgreSQL 18 released in 2025.  
   https://www.postgresql.org/docs/18/functions-window.html  
   https://www.postgresql.org/docs/18/functions-aggregate.html  
   *Relevance:* Technical reference for window functions such as `LEAD()` and `ROW_NUMBER()`, aggregation using `STRING_AGG()`, conditional aggregation using `FILTER`, and continuous percentile calculations using `PERCENTILE_CONT()`.

6. Fehrer, T., Moder, L., & Röglinger, M. (2025). An Interactive Approach for Group-Based Event Log Exploration. *Information Systems*, 134, 102575.  
   https://doi.org/10.1016/j.is.2025.102575  
   *Relevance:* Supports grouping event-log cases and variants by domain attributes and subcategories (such as purchasing category and spend area) to compare sub-cohort workflows without relying solely on pooled aggregates.

*Scope note:* These sources explain and support the relational modeling, SQL analytics and cohort-grouping approaches used in ProcureAtlas. ProcureAtlas does not implement Microsoft Power Automate Process Mining software, reproduce Fehrer et al. (2025) or claim that these sources dictate the project's specific cohort boundaries, sample-size filters or clearance-window cutoffs.
